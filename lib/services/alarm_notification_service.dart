/// Alarm Notification Service
/// 
/// Handles incoming music notifications with alarm-style behavior:
/// - Full-screen popup even when app is closed
/// - Wakes device from sleep
/// - Shows over lock screen
/// - High-priority notification with vibration

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vibration/vibration.dart';

import '../models/play_request_model.dart';

class AlarmNotificationService {
  static final AlarmNotificationService _instance = AlarmNotificationService._internal();
  factory AlarmNotificationService() => _instance;
  AlarmNotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  StreamSubscription<DocumentSnapshot>? _firestoreSubscription;
  
  // Callback to show incoming music screen
  Function(PlayRequest)? onIncomingMusic;
  
  // Global navigator key for showing screens
  static GlobalKey<NavigatorState>? navigatorKey;
  
  // Method channel for bringing app to foreground
  static const MethodChannel _channel = MethodChannel('com.frndsmusic/alarm');

  Future<void> initialize() async {
    // Initialize local notifications with high importance channel
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    
    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
    
    // Create high-priority notification channel for Android
    await _createNotificationChannel();
    
    // Request notification permission
    await _requestPermissions();
  }

  Future<void> _createNotificationChannel() async {
    const channel = AndroidNotificationChannel(
      'incoming_music_channel',
      'Incoming Music',
      description: 'Notifications for incoming music from friends',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    
    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  Future<void> _requestPermissions() async {
    // Request Android notification permissions
    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Handle notification tap - the app will be opened and show the music screen
    debugPrint('Notification tapped: ${response.payload}');
  }

  /// Start listening for incoming music requests
  void startListening(String userId) {
    _firestoreSubscription?.cancel();
    
    _firestoreSubscription = FirebaseFirestore.instance
        .collection('play_requests')
        .doc(userId)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists) {
            final data = snapshot.data()!;
            final isProcessed = data['isProcessed'] ?? false;
            
            if (!isProcessed) {
              final request = PlayRequest.fromMap(data, snapshot.id);
              _handleIncomingMusic(request);
            }
          }
        });
    
    debugPrint('AlarmNotificationService: Started listening for user $userId');
  }

  /// Stop listening for incoming music
  void stopListening() {
    _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    debugPrint('AlarmNotificationService: Stopped listening');
  }

  /// Handle incoming music - show alarm-style notification
  Future<void> _handleIncomingMusic(PlayRequest request) async {
    debugPrint('Incoming music from ${request.senderName}: ${request.localFileName ?? request.trackInfo?.name}');
    
    // Trigger vibration
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(pattern: [0, 500, 200, 500, 200, 500]);
    }
    
    // Try to bring app to foreground automatically (alarm behavior)
    await _bringAppToForeground();
    
    // Show full-screen notification as fallback
    await _showFullScreenNotification(request);
    
    // Mark as processed but NOT yet playback started
    await _markAsProcessed(request.id);
    
    // Trigger callback to show incoming music screen
    if (onIncomingMusic != null) {
      onIncomingMusic!(request);
    }
  }
  
  /// Try to bring app to foreground like an alarm
  Future<void> _bringAppToForeground() async {
    try {
      // Use platform channel to wake screen and bring app to foreground
      await _channel.invokeMethod('bringToForeground');
    } catch (e) {
      debugPrint('Could not bring app to foreground: $e');
      // Fallback: the notification with fullScreenIntent should handle this
    }
  }
  
  /// Update Firestore to confirm playback started (called from IncomingMusicScreen)
  /// The requestId should be the userId since that's the document ID in play_requests
  static Future<void> confirmPlaybackStarted(String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('play_requests')
          .doc(userId)
          .update({
            'playbackStarted': true,
            'playbackStartedAt': FieldValue.serverTimestamp(),
          });
      debugPrint('AlarmNotificationService: Playback confirmed for user: $userId');
    } catch (e) {
      debugPrint('AlarmNotificationService: Error confirming playback: $e');
    }
  }

  /// Show full-screen alarm-style notification
  Future<void> _showFullScreenNotification(PlayRequest request) async {
    final songName = request.localFileName ?? request.trackInfo?.name ?? 'Unknown Song';
    
    const androidDetails = AndroidNotificationDetails(
      'incoming_music_channel',
      'Incoming Music',
      channelDescription: 'Notifications for incoming music from friends',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,  // This makes it show like an alarm
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
      ongoing: true,  // Cannot be swiped away
      autoCancel: false,
      ticker: 'Incoming music from friend',
    );
    
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    
    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '🎵 ${request.senderName} is playing music!',
      songName,
      details,
      payload: request.localFileUrl ?? request.trackUri,
    );
  }

  /// Mark play request as processed
  Future<void> _markAsProcessed(String requestId) async {
    try {
      await FirebaseFirestore.instance
          .collection('play_requests')
          .doc(requestId)
          .update({'isProcessed': true});
    } catch (e) {
      debugPrint('Error marking request as processed: $e');
    }
  }

  /// Cancel all notifications
  Future<void> cancelAllNotifications() async {
    await _notifications.cancelAll();
    Vibration.cancel();
  }

  /// Check if user is logged in and start listening
  void checkAndStartListening() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      startListening(user.uid);
    }
  }
}
