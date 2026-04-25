/// Background Service
/// 
/// Implements background execution for the listener app using native Android
/// foreground service. The native service listens to Firestore directly and
/// launches a full-screen activity when incoming music arrives.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Background service for maintaining Firestore listener when app is in background
/// Uses native Android foreground service with direct Firestore listening in Kotlin
class BackgroundService {
  static const _serviceChannel = MethodChannel('com.frndsmusic/service');
  static bool _initialized = false;

  /// Initialize the background service
  /// Call this in main() before runApp()
  static Future<void> initialize() async {
    _initialized = true;
    debugPrint('BackgroundService: Initialized');
  }

  /// Start the background service with Firestore listener
  /// Call this when user enters Listener mode
  static Future<void> startService() async {
    if (!_initialized) {
      debugPrint('BackgroundService: Not initialized');
      return;
    }
    
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      debugPrint('BackgroundService: No user logged in');
      return;
    }
    
    try {
      final result = await _serviceChannel.invokeMethod('startListenerService', {
        'userId': userId,
      });
      debugPrint('BackgroundService: Started = $result');
    } catch (e) {
      debugPrint('BackgroundService: Error starting service - $e');
    }
  }

  /// Stop the background service
  /// Call this when user leaves Listener mode
  static Future<void> stopService() async {
    if (!_initialized) {
      debugPrint('BackgroundService: Not initialized');
      return;
    }
    
    try {
      final result = await _serviceChannel.invokeMethod('stopListenerService');
      debugPrint('BackgroundService: Stopped = $result');
    } catch (e) {
      debugPrint('BackgroundService: Error stopping service - $e');
    }
  }

  /// Check if service is running
  static Future<bool> isRunning() async {
    if (!_initialized) return false;
    
    try {
      final result = await _serviceChannel.invokeMethod('isServiceRunning');
      return result as bool;
    } catch (e) {
      debugPrint('BackgroundService: Error checking status - $e');
      return false;
    }
  }

  /// Update notification content (placeholder for future use)
  static void updateNotification(String title, String content) {
    debugPrint('BackgroundService: Update notification - $title: $content');
  }
}
