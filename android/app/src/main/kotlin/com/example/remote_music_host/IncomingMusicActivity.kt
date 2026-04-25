package com.example.remote_music_host

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.View
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.URLEncoder

/**
 * Full-screen Activity that displays over lock screen when incoming music arrives.
 * This acts EXACTLY like an incoming phone call:
 * - Shows over lock screen
 * - Shows when app is closed
 * - Shows when in another app
 * - Takes over the entire screen
 * - Wakes device and turns screen on
 */
class IncomingMusicActivity : FlutterActivity() {
    
    companion object {
        const val EXTRA_SENDER_NAME = "sender_name"
        const val EXTRA_SONG_NAME = "song_name"
        const val EXTRA_AUDIO_URL = "audio_url"
        const val EXTRA_REQUEST_ID = "request_id"
        private const val CHANNEL = "com.frndsmusic/incoming"
        
        @Volatile
        private var isActivityVisible = false
        
        fun isShowing(): Boolean = isActivityVisible
        
        fun createIntent(
            context: Context,
            senderName: String,
            songName: String,
            audioUrl: String,
            requestId: String
        ): Intent {
            return Intent(context, IncomingMusicActivity::class.java).apply {
                // Critical flags for showing like an incoming call
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_ACTIVITY_NO_USER_ACTION or
                        Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS
                addFlags(Intent.FLAG_FROM_BACKGROUND)
                putExtra(EXTRA_SENDER_NAME, senderName)
                putExtra(EXTRA_SONG_NAME, songName)
                putExtra(EXTRA_AUDIO_URL, audioUrl)
                putExtra(EXTRA_REQUEST_ID, requestId)
            }
        }
    }
    
    private var wakeLock: PowerManager.WakeLock? = null
    private var screenWakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    
    override fun onCreate(savedInstanceState: Bundle?) {
        android.util.Log.d("IncomingMusicActivity", "onCreate called - Setting up full-screen alarm")
        
        // Setup window flags BEFORE super.onCreate() - this is critical
        setupFullScreenAlarmWindow()
        
        super.onCreate(savedInstanceState)
        
        // Acquire wake locks to keep device awake and screen on
        acquireWakeLocks()
        
        // Cancel any notification since we're now showing full-screen
        cancelNotification()
        
        isActivityVisible = true
        
        android.util.Log.d("IncomingMusicActivity", "Activity created - Song: ${intent.getStringExtra(EXTRA_SONG_NAME)}")
    }
    
    private fun setupFullScreenAlarmWindow() {
        // These flags are CRITICAL for showing over lock screen like a phone call
        
        // For Android 8.1+ (API 27+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            
            // Request to dismiss keyguard (lock screen)
            val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            keyguardManager.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() {
                    android.util.Log.d("IncomingMusicActivity", "Keyguard dismissed successfully")
                }
                override fun onDismissCancelled() {
                    android.util.Log.d("IncomingMusicActivity", "Keyguard dismiss cancelled - still showing over lock screen")
                }
                override fun onDismissError() {
                    android.util.Log.d("IncomingMusicActivity", "Keyguard dismiss error")
                }
            })
        }
        
        // Add ALL the window flags needed for alarm-style behavior
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_FULLSCREEN or
            WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
        )
        
        // Make it show above lock screen
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            window.attributes.layoutInDisplayCutoutMode = 
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        
        // Hide system UI for true full screen
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
            View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
            View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_FULLSCREEN or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        )
        
        // Block back button on Android 13+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT
            ) {
                android.util.Log.d("IncomingMusicActivity", "Back button blocked - user must interact with UI")
            }
        }
    }
    
    private fun acquireWakeLocks() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        
        // Screen wake lock - turns on and keeps screen bright
        @Suppress("DEPRECATION")
        screenWakeLock = powerManager.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
            PowerManager.ACQUIRE_CAUSES_WAKEUP or
            PowerManager.ON_AFTER_RELEASE,
            "frndsmusic:screen"
        )
        screenWakeLock?.acquire(10 * 60 * 1000L) // 10 minutes max
        
        // Partial wake lock - keeps CPU running
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "frndsmusic:cpu"
        )
        wakeLock?.acquire(10 * 60 * 1000L) // 10 minutes max
        
        android.util.Log.d("IncomingMusicActivity", "Wake locks acquired")
    }
    
    private fun cancelNotification() {
        try {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.cancel(ListenerService.ALARM_NOTIFICATION_ID)
        } catch (e: Exception) {
            android.util.Log.e("IncomingMusicActivity", "Error canceling notification: ${e.message}")
        }
    }
    
    private fun releaseWakeLocks() {
        screenWakeLock?.let {
            if (it.isHeld) it.release()
        }
        screenWakeLock = null
        
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
        
        android.util.Log.d("IncomingMusicActivity", "Wake locks released")
    }
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Setup method channel for Flutter to control this activity
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "dismiss" -> {
                    android.util.Log.d("IncomingMusicActivity", "Dismiss called from Flutter")
                    releaseWakeLocks()
                    // Cancel the notification
                    cancelNotification()
                    finishAndRemoveTask()
                    result.success(true)
                }
                "keepScreenOn" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(true)
                }
                "isFullScreen" -> {
                    result.success(true)
                }
                // Music control methods - delegate to ListenerService
                "pauseMusic" -> {
                    val success = ListenerService.pauseMusic()
                    result.success(success)
                }
                "resumeMusic" -> {
                    val success = ListenerService.resumeMusic()
                    result.success(success)
                }
                "stopMusic" -> {
                    ListenerService.stopMusic()
                    result.success(true)
                }
                "isMusicPlaying" -> {
                    result.success(ListenerService.isMusicPlaying)
                }
                "isPauseLocked" -> {
                    result.success(ListenerService.isPauseLocked)
                }
                "getRemainingLockTime" -> {
                    result.success(ListenerService.getRemainingLockTime())
                }
                "getCurrentSongInfo" -> {
                    result.success(mapOf(
                        "songName" to ListenerService.currentSongName,
                        "senderName" to ListenerService.currentSenderName,
                        "isPlaying" to ListenerService.isMusicPlaying,
                        "isPauseLocked" to ListenerService.isPauseLocked,
                        "remainingLockTime" to ListenerService.getRemainingLockTime()
                    ))
                }
                else -> result.notImplemented()
            }
        }
        
        android.util.Log.d("IncomingMusicActivity", "Flutter engine configured")
    }
    
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        android.util.Log.d("IncomingMusicActivity", "onNewIntent - New music arriving while already showing")
        // Update the intent with new data
        setIntent(intent)
    }
    
    override fun onDestroy() {
        android.util.Log.d("IncomingMusicActivity", "Activity destroyed")
        isActivityVisible = false
        releaseWakeLocks()
        super.onDestroy()
    }
    
    override fun onPause() {
        super.onPause()
        android.util.Log.d("IncomingMusicActivity", "onPause - NOT releasing wake lock")
        // Don't release wake lock on pause - we want to stay visible
    }
    
    override fun onResume() {
        super.onResume()
        android.util.Log.d("IncomingMusicActivity", "onResume - Ensuring full screen")
        isActivityVisible = true
        
        // Re-ensure screen stays on and we're in full screen
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        
        // Re-hide system UI
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
            View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
            View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_FULLSCREEN or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        )
    }
    
    override fun onStop() {
        super.onStop()
        android.util.Log.d("IncomingMusicActivity", "onStop called")
        // Don't mark as invisible here - we might just be going to lock screen
    }
    
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Block back button - user must use Flutter UI buttons
        android.util.Log.d("IncomingMusicActivity", "Back button blocked")
    }
    
    override fun getInitialRoute(): String {
        // Pass data to Flutter via initial route
        val senderName = intent.getStringExtra(EXTRA_SENDER_NAME) ?: "Friend"
        val songName = intent.getStringExtra(EXTRA_SONG_NAME) ?: "Unknown"
        val audioUrl = intent.getStringExtra(EXTRA_AUDIO_URL) ?: ""
        val requestId = intent.getStringExtra(EXTRA_REQUEST_ID) ?: ""
        
        // Properly URL encode all parameters
        val encodedSender = URLEncoder.encode(senderName, "UTF-8")
        val encodedSong = URLEncoder.encode(songName, "UTF-8")
        val encodedUrl = URLEncoder.encode(audioUrl, "UTF-8")
        val encodedId = URLEncoder.encode(requestId, "UTF-8")
        
        val route = "/incoming?sender=$encodedSender&song=$encodedSong&url=$encodedUrl&id=$encodedId"
        android.util.Log.d("IncomingMusicActivity", "Initial route: $route")
        
        return route
    }
}
