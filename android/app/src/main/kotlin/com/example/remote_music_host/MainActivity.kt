package com.example.remote_music_host

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.google.firebase.auth.FirebaseAuth

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.frndsmusic/alarm"
    private val SERVICE_CHANNEL = "com.frndsmusic/service"
    private val PERMISSION_CHANNEL = "com.frndsmusic/permissions"
    private val MUSIC_CONTROL_CHANNEL = "com.frndsmusic/music_control"
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Music control channel for controlling playback from Flutter
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MUSIC_CONTROL_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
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
        
        // Permission channel for checking and requesting permissions
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSION_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "canDrawOverlays" -> {
                    result.success(canDrawOverlays())
                }
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "canScheduleExactAlarms" -> {
                    result.success(canScheduleExactAlarms())
                }
                "requestExactAlarmPermission" -> {
                    requestExactAlarmPermission()
                    result.success(true)
                }
                "isIgnoringBatteryOptimizations" -> {
                    result.success(isIgnoringBatteryOptimizations())
                }
                "requestBatteryOptimizationExemption" -> {
                    requestBatteryOptimizationExemption()
                    result.success(true)
                }
                "canUseFullScreenIntent" -> {
                    result.success(canUseFullScreenIntent())
                }
                "requestFullScreenIntentPermission" -> {
                    requestFullScreenIntentPermission()
                    result.success(true)
                }
                "checkAllPermissions" -> {
                    result.success(mapOf(
                        "canDrawOverlays" to canDrawOverlays(),
                        "canScheduleExactAlarms" to canScheduleExactAlarms(),
                        "isIgnoringBatteryOptimizations" to isIgnoringBatteryOptimizations(),
                        "canUseFullScreenIntent" to canUseFullScreenIntent()
                    ))
                }
                else -> result.notImplemented()
            }
        }
        
        // Alarm channel for waking device
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "bringToForeground" -> {
                    bringAppToForeground()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        
        // Service channel for foreground service control
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SERVICE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startListenerService" -> {
                    val userId = call.argument<String>("userId") 
                        ?: FirebaseAuth.getInstance().currentUser?.uid
                    
                    if (userId != null) {
                        ListenerService.startService(this, userId)
                        // Save preference for boot receiver
                        getSharedPreferences("frnds_music_prefs", Context.MODE_PRIVATE)
                            .edit()
                            .putBoolean("listener_mode_active", true)
                            .putString("listener_user_id", userId)
                            .apply()
                        result.success(true)
                    } else {
                        result.error("NO_USER", "No user ID available", null)
                    }
                }
                "stopListenerService" -> {
                    ListenerService.stopService(this)
                    // Clear preference
                    getSharedPreferences("frnds_music_prefs", Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean("listener_mode_active", false)
                        .remove("listener_user_id")
                        .apply()
                    result.success(true)
                }
                "isServiceRunning" -> {
                    result.success(ListenerService.isServiceRunning())
                }
                else -> result.notImplemented()
            }
        }
    }
    
    // Check if app can draw overlays (show over other apps)
    private fun canDrawOverlays(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }
    
    // Request overlay permission
    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName")
            )
            startActivity(intent)
        }
    }
    
    // Check if app can schedule exact alarms
    private fun canScheduleExactAlarms(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
    }
    
    // Request exact alarm permission
    private fun requestExactAlarmPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
            startActivity(intent)
        }
    }
    
    // Check if app is ignoring battery optimizations
    private fun isIgnoringBatteryOptimizations(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            powerManager.isIgnoringBatteryOptimizations(packageName)
        } else {
            true
        }
    }
    
    // Request battery optimization exemption
    private fun requestBatteryOptimizationExemption() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
            intent.data = Uri.parse("package:$packageName")
            startActivity(intent)
        }
    }
    
    // Check if app can use full-screen intent (Android 14+)
    private fun canUseFullScreenIntent(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.canUseFullScreenIntent()
        } else {
            true
        }
    }
    
    // Request full-screen intent permission (Android 14+)
    private fun requestFullScreenIntentPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
            intent.data = Uri.parse("package:$packageName")
            startActivity(intent)
        }
    }
    
    private fun bringAppToForeground() {
        // Wake up the screen
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        val wakeLock = powerManager.newWakeLock(
            PowerManager.FULL_WAKE_LOCK or
            PowerManager.ACQUIRE_CAUSES_WAKEUP or
            PowerManager.ON_AFTER_RELEASE,
            "frndsmusic:alarm"
        )
        wakeLock.acquire(10000) // 10 seconds
        
        // Turn screen on and show over lock screen
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            keyguardManager.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
        
        // Release wake lock after a short delay
        wakeLock.release()
    }
}
