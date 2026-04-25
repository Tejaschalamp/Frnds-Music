/// Permission Service
/// 
/// Handles checking and requesting special Android permissions needed for
/// the app to work properly:
/// - Display over other apps (SYSTEM_ALERT_WINDOW)
/// - Schedule exact alarms
/// - Ignore battery optimizations
/// - Full-screen intent (Android 14+)

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

class PermissionService {
  static const MethodChannel _channel = MethodChannel('com.frndsmusic/permissions');
  
  /// Check if app can draw overlays (show over other apps)
  static Future<bool> canDrawOverlays() async {
    try {
      return await _channel.invokeMethod('canDrawOverlays') ?? false;
    } catch (e) {
      debugPrint('Error checking overlay permission: $e');
      return true; // Assume true on error
    }
  }
  
  /// Request overlay permission
  static Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (e) {
      debugPrint('Error requesting overlay permission: $e');
    }
  }
  
  /// Check if app can schedule exact alarms
  static Future<bool> canScheduleExactAlarms() async {
    try {
      return await _channel.invokeMethod('canScheduleExactAlarms') ?? false;
    } catch (e) {
      debugPrint('Error checking exact alarm permission: $e');
      return true;
    }
  }
  
  /// Request exact alarm permission
  static Future<void> requestExactAlarmPermission() async {
    try {
      await _channel.invokeMethod('requestExactAlarmPermission');
    } catch (e) {
      debugPrint('Error requesting exact alarm permission: $e');
    }
  }
  
  /// Check if app is ignoring battery optimizations
  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _channel.invokeMethod('isIgnoringBatteryOptimizations') ?? false;
    } catch (e) {
      debugPrint('Error checking battery optimization: $e');
      return true;
    }
  }
  
  /// Request battery optimization exemption
  static Future<void> requestBatteryOptimizationExemption() async {
    try {
      await _channel.invokeMethod('requestBatteryOptimizationExemption');
    } catch (e) {
      debugPrint('Error requesting battery exemption: $e');
    }
  }
  
  /// Check if app can use full-screen intent (Android 14+)
  static Future<bool> canUseFullScreenIntent() async {
    try {
      return await _channel.invokeMethod('canUseFullScreenIntent') ?? false;
    } catch (e) {
      debugPrint('Error checking full-screen intent permission: $e');
      return true;
    }
  }
  
  /// Request full-screen intent permission (Android 14+)
  static Future<void> requestFullScreenIntentPermission() async {
    try {
      await _channel.invokeMethod('requestFullScreenIntentPermission');
    } catch (e) {
      debugPrint('Error requesting full-screen intent permission: $e');
    }
  }
  
  /// Check all special permissions at once
  static Future<Map<String, bool>> checkAllPermissions() async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>('checkAllPermissions');
      if (result != null) {
        return result.map((key, value) => MapEntry(key.toString(), value as bool));
      }
      return {
        'canDrawOverlays': true,
        'canScheduleExactAlarms': true,
        'isIgnoringBatteryOptimizations': true,
        'canUseFullScreenIntent': true,
      };
    } catch (e) {
      debugPrint('Error checking all permissions: $e');
      return {
        'canDrawOverlays': true,
        'canScheduleExactAlarms': true,
        'isIgnoringBatteryOptimizations': true,
        'canUseFullScreenIntent': true,
      };
    }
  }
  
  /// Check if all required permissions are granted
  static Future<bool> hasAllRequiredPermissions() async {
    final permissions = await checkAllPermissions();
    return permissions.values.every((granted) => granted);
  }
  
  /// Request all missing permissions
  static Future<void> requestAllMissingPermissions() async {
    final permissions = await checkAllPermissions();
    
    if (!(permissions['canDrawOverlays'] ?? true)) {
      await requestOverlayPermission();
    }
    if (!(permissions['canScheduleExactAlarms'] ?? true)) {
      await requestExactAlarmPermission();
    }
    if (!(permissions['isIgnoringBatteryOptimizations'] ?? true)) {
      await requestBatteryOptimizationExemption();
    }
    if (!(permissions['canUseFullScreenIntent'] ?? true)) {
      await requestFullScreenIntentPermission();
    }
  }
}
