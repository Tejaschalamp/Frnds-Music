package com.example.remote_music_host

import android.app.*
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.ListenerRegistration

/**
 * Foreground Service that listens to Firestore for incoming music requests.
 * When music arrives:
 * 1. Immediately starts playing the music (like a phone call ringing)
 * 2. Short vibration to alert user
 * 3. Shows full-screen activity
 * 4. Pause is locked for first 5 seconds
 */
class ListenerService : Service() {
    
    companion object {
        const val CHANNEL_ID = "frnds_music_listener"
        const val ALARM_CHANNEL_ID = "frnds_music_alarm"
        const val NOTIFICATION_ID = 1001
        const val ALARM_NOTIFICATION_ID = 1002
        const val ACTION_START = "com.frndsmusic.START_LISTENER"
        const val ACTION_STOP = "com.frndsmusic.STOP_LISTENER"
        const val ACTION_START_WITH_USER = "com.frndsmusic.START_LISTENER_WITH_USER"
        const val ACTION_PAUSE_MUSIC = "com.frndsmusic.PAUSE_MUSIC"
        const val ACTION_RESUME_MUSIC = "com.frndsmusic.RESUME_MUSIC"
        const val ACTION_STOP_MUSIC = "com.frndsmusic.STOP_MUSIC"
        const val EXTRA_USER_ID = "user_id"
        
        private var isRunning = false
        private var instance: ListenerService? = null
        
        // Music playback state - accessible from activity
        var isMusicPlaying = false
            private set
        var isPauseLocked = true  // Locked for first 5 seconds
            private set
        var currentSongName: String = ""
            private set
        var currentSenderName: String = ""
            private set
        var musicStartTime: Long = 0
            private set
        
        fun isServiceRunning(): Boolean = isRunning
        
        fun startService(context: Context, userId: String? = null) {
            val intent = Intent(context, ListenerService::class.java).apply {
                action = if (userId != null) ACTION_START_WITH_USER else ACTION_START
                userId?.let { putExtra(EXTRA_USER_ID, it) }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
        
        fun stopService(context: Context) {
            val intent = Intent(context, ListenerService::class.java).apply {
                action = ACTION_STOP
            }
            context.stopService(intent)
        }
        
        // Called from Flutter/Activity to pause music (only works after 5 seconds)
        fun pauseMusic(): Boolean {
            if (isPauseLocked) {
                android.util.Log.d("ListenerService", "Pause locked - ${5 - (System.currentTimeMillis() - musicStartTime) / 1000} seconds remaining")
                return false
            }
            instance?.mediaPlayer?.pause()
            isMusicPlaying = false
            android.util.Log.d("ListenerService", "Music paused")
            return true
        }
        
        // Called from Flutter/Activity to resume music
        fun resumeMusic(): Boolean {
            instance?.mediaPlayer?.start()
            isMusicPlaying = true
            android.util.Log.d("ListenerService", "Music resumed")
            return true
        }
        
        // Called from Flutter/Activity to stop music completely
        fun stopMusic() {
            instance?.stopMusicPlayback()
        }
        
        // Get remaining lock time in seconds
        fun getRemainingLockTime(): Int {
            if (!isPauseLocked) return 0
            val elapsed = (System.currentTimeMillis() - musicStartTime) / 1000
            return maxOf(0, (5 - elapsed).toInt())
        }
    }
    
    private var wakeLock: PowerManager.WakeLock? = null
    private var firestoreListener: ListenerRegistration? = null
    private var currentUserId: String? = null
    private var mediaPlayer: MediaPlayer? = null
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())
    
    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannels()
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val userId = FirebaseAuth.getInstance().currentUser?.uid
                if (userId != null) {
                    startListening(userId)
                } else {
                    android.util.Log.e("ListenerService", "No user logged in")
                    stopSelf()
                }
            }
            ACTION_START_WITH_USER -> {
                val userId = intent.getStringExtra(EXTRA_USER_ID)
                if (userId != null) {
                    startListening(userId)
                } else {
                    stopSelf()
                }
            }
            ACTION_STOP -> stopListening()
            ACTION_PAUSE_MUSIC -> pauseMusic()
            ACTION_RESUME_MUSIC -> resumeMusic()
            ACTION_STOP_MUSIC -> stopMusicPlayback()
        }
        return START_STICKY // Restart if killed by system
    }
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    private fun startListening(userId: String) {
        if (isRunning && currentUserId == userId) return
        
        // Stop existing listener if switching users
        firestoreListener?.remove()
        
        isRunning = true
        currentUserId = userId
        
        // Acquire partial wake lock to keep CPU running
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "frndsmusic:listenerlock"
        ).apply {
            acquire(60 * 60 * 1000L) // 60 minutes max
        }
        
        // Create notification for foreground service
        val notification = createNotification()
        
        // Start as foreground service with appropriate type for Android 14+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, 
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC or
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        
        // Start listening to Firestore for incoming music
        startFirestoreListener(userId)
        
        android.util.Log.d("ListenerService", "Listener service started for user: $userId")
    }
    
    private fun startFirestoreListener(userId: String) {
        firestoreListener = FirebaseFirestore.getInstance()
            .collection("play_requests")
            .document(userId)
            .addSnapshotListener { snapshot, error ->
                if (error != null) {
                    android.util.Log.e("ListenerService", "Firestore error: ${error.message}")
                    return@addSnapshotListener
                }
                
                if (snapshot != null && snapshot.exists()) {
                    val data = snapshot.data ?: return@addSnapshotListener
                    val isProcessed = data["isProcessed"] as? Boolean ?: false
                    
                    if (!isProcessed) {
                        val senderName = data["senderName"] as? String ?: "Friend"
                        val localFileName = data["localFileName"] as? String ?: "Unknown Song"
                        val localFileUrl = data["localFileUrl"] as? String ?: ""
                        val requestId = snapshot.id
                        
                        android.util.Log.d("ListenerService", "Incoming music: $localFileName from $senderName")
                        
                        // Handle incoming music
                        handleIncomingMusic(senderName, localFileName, localFileUrl, requestId)
                    }
                }
            }
    }
    
    private fun handleIncomingMusic(senderName: String, songName: String, audioUrl: String, requestId: String) {
        android.util.Log.d("ListenerService", "=== INCOMING MUSIC ===")
        android.util.Log.d("ListenerService", "From: $senderName")
        android.util.Log.d("ListenerService", "Song: $songName")
        android.util.Log.d("ListenerService", "URL length: ${audioUrl.length}")
        
        // Store current song info
        currentSongName = songName
        currentSenderName = senderName
        
        // Step 1: Wake up device
        wakeUpDevice()
        
        // Step 2: Short vibration to alert user
        vibrateShort()
        
        // Step 3: Start playing the actual music IMMEDIATELY from the service
        // This ensures music plays even if activity can't launch
        startMusicPlayback(audioUrl)
        
        // Step 4: Show notification with full-screen intent
        showAlarmNotification(senderName, songName, audioUrl, requestId)
        
        // Step 5: Try to launch the full-screen activity
        handler.postDelayed({
            launchIncomingMusicActivity(senderName, songName, audioUrl, requestId)
        }, 200)
        
        // Step 6: Mark as processed in Firestore
        markAsProcessed(requestId)
        
        // Step 7: Unlock pause after 5 seconds
        isPauseLocked = true
        handler.postDelayed({
            isPauseLocked = false
            android.util.Log.d("ListenerService", "Pause unlocked - user can now pause")
        }, 5000)
    }
    
    private fun startMusicPlayback(audioUrl: String) {
        try {
            android.util.Log.d("ListenerService", "Starting music playback from service...")
            
            // Release any existing player
            mediaPlayer?.release()
            
            // Create new MediaPlayer with proper audio attributes
            mediaPlayer = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .build()
                )
                
                setOnPreparedListener { mp ->
                    android.util.Log.d("ListenerService", "MediaPlayer prepared, starting playback")
                    mp.start()
                    isMusicPlaying = true
                    musicStartTime = System.currentTimeMillis()
                    
                    // Short vibration when music starts
                    vibrateShort()
                }
                
                setOnCompletionListener {
                    android.util.Log.d("ListenerService", "Music playback completed")
                    isMusicPlaying = false
                    isPauseLocked = false
                }
                
                setOnErrorListener { _, what, extra ->
                    android.util.Log.e("ListenerService", "MediaPlayer error: what=$what, extra=$extra")
                    isMusicPlaying = false
                    isPauseLocked = false
                    true
                }
                
                // Set data source and prepare asynchronously
                setDataSource(audioUrl)
                prepareAsync()
            }
            
            // Set volume to max
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val maxVolume = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, maxVolume, 0)
            
        } catch (e: Exception) {
            android.util.Log.e("ListenerService", "Error starting music: ${e.message}")
            e.printStackTrace()
        }
    }
    
    private fun stopMusicPlayback() {
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
            mediaPlayer = null
            isMusicPlaying = false
            isPauseLocked = false
            android.util.Log.d("ListenerService", "Music stopped")
        } catch (e: Exception) {
            android.util.Log.e("ListenerService", "Error stopping music: ${e.message}")
        }
    }
    
    private fun vibrateShort() {
        try {
            // Short vibration pattern - just to notify user
            val pattern = longArrayOf(0, 200, 100, 200)
            
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                val vibrator = vibratorManager.defaultVibrator
                val effect = VibrationEffect.createWaveform(pattern, -1)
                vibrator.vibrate(effect)
            } else {
                @Suppress("DEPRECATION")
                val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val effect = VibrationEffect.createWaveform(pattern, -1)
                    vibrator.vibrate(effect)
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, -1)
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("ListenerService", "Vibration error: ${e.message}")
        }
    }
    
    private fun wakeUpDevice() {
        try {
            android.util.Log.d("ListenerService", "Waking up device...")
            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            
            // Full wake lock - turns screen on and keeps it bright
            @Suppress("DEPRECATION")
            val screenWakeLock = powerManager.newWakeLock(
                PowerManager.FULL_WAKE_LOCK or
                PowerManager.ACQUIRE_CAUSES_WAKEUP or
                PowerManager.ON_AFTER_RELEASE,
                "frndsmusic:wakescreen"
            )
            screenWakeLock.acquire(60 * 1000L) // 60 seconds to show the activity
            
            // Also acquire a screen bright wake lock for good measure
            @Suppress("DEPRECATION")
            val brightWakeLock = powerManager.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "frndsmusic:brightscreen"
            )
            brightWakeLock.acquire(60 * 1000L) // 60 seconds
            
            android.util.Log.d("ListenerService", "Device wake locks acquired")
        } catch (e: Exception) {
            android.util.Log.e("ListenerService", "Wake up error: ${e.message}")
        }
    }
    
    private fun launchIncomingMusicActivity(senderName: String, songName: String, audioUrl: String, requestId: String) {
        try {
            android.util.Log.d("ListenerService", "Launching IncomingMusicActivity...")
            
            val intent = IncomingMusicActivity.createIntent(this, senderName, songName, audioUrl, requestId)
            
            // CRITICAL: These flags ensure the activity shows over lock screen and other apps
            // like an incoming phone call
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
            intent.addFlags(Intent.FLAG_ACTIVITY_BROUGHT_TO_FRONT)
            intent.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            
            // For Android 10+ (API 29+), we need special handling for background activity starts
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // The notification with fullScreenIntent should handle this
                // but let's also try direct launch
                android.util.Log.d("ListenerService", "Android 10+ detected - relying on fullScreenIntent")
            }
            
            startActivity(intent)
            android.util.Log.d("ListenerService", "IncomingMusicActivity launch command sent")
        } catch (e: Exception) {
            android.util.Log.e("ListenerService", "Error launching activity: ${e.message}")
            e.printStackTrace()
        }
    }
    
    private fun showAlarmNotification(senderName: String, songName: String, audioUrl: String, requestId: String) {
        // Create full-screen intent
        val fullScreenIntent = IncomingMusicActivity.createIntent(this, senderName, songName, audioUrl, requestId)
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            System.currentTimeMillis().toInt(), // Unique request code
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        // Use CATEGORY_ALARM for true alarm-style behavior
        val notification = NotificationCompat.Builder(this, ALARM_CHANNEL_ID)
            .setContentTitle("🎵 $senderName is playing music!")
            .setContentText("$songName - Tap to view")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)  // CATEGORY_ALARM for full-screen behavior
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(fullScreenPendingIntent, true)  // true = high priority
            .setAutoCancel(false)
            .setOngoing(true)
            .setSound(null)  // No notification sound - we're playing music
            .setDefaults(0)  // No default sounds or vibrations
            .build()
        
        val notificationManager = getSystemService(NotificationManager::class.java)
        notificationManager.notify(ALARM_NOTIFICATION_ID, notification)
        
        android.util.Log.d("ListenerService", "Alarm notification shown with fullScreenIntent")
    }
    
    private fun markAsProcessed(requestId: String) {
        FirebaseFirestore.getInstance()
            .collection("play_requests")
            .document(requestId)
            .update("isProcessed", true)
            .addOnSuccessListener {
                android.util.Log.d("ListenerService", "Marked as processed: $requestId")
            }
            .addOnFailureListener { e ->
                android.util.Log.e("ListenerService", "Error marking processed: ${e.message}")
            }
    }
    
    private fun stopListening() {
        isRunning = false
        currentUserId = null
        
        // Remove Firestore listener
        firestoreListener?.remove()
        firestoreListener = null
        
        // Release wake lock
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
        
        // Stop media player
        stopMusicPlayback()
        
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        android.util.Log.d("ListenerService", "Listener service stopped")
    }
    
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager = getSystemService(NotificationManager::class.java)
            
            // Low-priority channel for background service
            val serviceChannel = NotificationChannel(
                CHANNEL_ID,
                "Music Listener",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Listening for incoming music from friends"
                setShowBadge(false)
            }
            
            // CRITICAL: High-priority channel for alarm notifications
            // This must have IMPORTANCE_HIGH and proper settings for full-screen intent to work
            val alarmChannel = NotificationChannel(
                ALARM_CHANNEL_ID,
                "Incoming Music Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Full-screen alerts when friends send music"
                setShowBadge(true)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 200, 500, 200, 500, 200, 500)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setBypassDnd(true) // Bypass Do Not Disturb
                enableLights(true)
                lightColor = android.graphics.Color.MAGENTA
                // Allow this channel to show full-screen intents
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    setAllowBubbles(true)
                }
            }
            
            notificationManager.createNotificationChannel(serviceChannel)
            notificationManager.createNotificationChannel(alarmChannel)
            
            android.util.Log.d("ListenerService", "Notification channels created")
        }
    }
    
    private fun createNotification(): Notification {
        // Intent to open app when notification is tapped
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        // Stop action
        val stopIntent = Intent(this, ListenerService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this, 1, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Frnds Music")
            .setContentText("Listening for incoming music...")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(true)
            .setContentIntent(pendingIntent)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopPendingIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }
    
    override fun onDestroy() {
        super.onDestroy()
        isRunning = false
        instance = null
        firestoreListener?.remove()
        firestoreListener = null
        stopMusicPlayback()
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
    }
    
    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        // Service will restart due to START_STICKY
        android.util.Log.d("ListenerService", "Task removed, service will restart")
    }
}
