package com.example.remote_music_host

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receiver to restart ListenerService after device reboot
 */
class BootReceiver : BroadcastReceiver() {
    
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            // Check if user was in listener mode before reboot
            val prefs = context.getSharedPreferences("frnds_music_prefs", Context.MODE_PRIVATE)
            val wasListening = prefs.getBoolean("listener_mode_active", false)
            val userId = prefs.getString("listener_user_id", null)
            
            if (wasListening && userId != null) {
                // Restart the listener service with saved user ID
                ListenerService.startService(context, userId)
                android.util.Log.d("BootReceiver", "Restarted ListenerService after boot for user: $userId")
            }
        }
    }
}
