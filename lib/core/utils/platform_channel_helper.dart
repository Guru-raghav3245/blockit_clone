import 'package:flutter/services.dart';

class PlatformChannelHelper {
  static const MethodChannel _channel = MethodChannel(
    'com.blockit/device_admin',
  );

  static const EventChannel _batteryStream = EventChannel(
    'com.blockit/battery_stream',
  );

  static const EventChannel _notificationStream = EventChannel(
    'com.blockit/notifications',
  );

  // ================== HABIT ALARMS ==================

  /// Native re-reads the saved habits and re-arms start/reminder/nudge alarms + widget.
  static Future<void> rescheduleHabitAlarms() async {
    try {
      await _channel.invokeMethod('rescheduleHabitAlarms');
    } catch (e) {}
  }

  static Future<void> cancelHabitAlarm(String id) async {
    try {
      await _channel.invokeMethod('cancelHabitAlarm', {'id': id});
    } catch (e) {}
  }

  static Future<void> cancelHabitNudge(String id) async {
    try {
      await _channel.invokeMethod('cancelHabitNudge', {'id': id});
    } catch (e) {}
  }

  // ================== SESSION-BLOCK PERMISSIONS ==================

  static Future<bool> isOverlayGranted() async {
    try {
      return await _channel.invokeMethod<bool>('isOverlayGranted') ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<void> openOverlaySettings() async {
    try {
      await _channel.invokeMethod('openOverlaySettings');
    } catch (e) {}
  }

  static Future<bool> isPostNotificationsGranted() async {
    try {
      return await _channel.invokeMethod<bool>('isPostNotificationsGranted') ??
          false;
    } catch (e) {
      return false;
    }
  }

  static Future<void> requestPostNotifications() async {
    try {
      await _channel.invokeMethod('requestPostNotifications');
    } catch (e) {}
  }

  // ================== EXISTING METHODS ==================

  static Future<bool> startLockTask() async {
    try {
      final result = await _channel.invokeMethod<bool>('startLockTask');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> stopLockTask() async {
    try {
      final result = await _channel.invokeMethod<bool>('stopLockTask');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> isDeviceAdminActive() async {
    try {
      final result = await _channel.invokeMethod<bool>('isDeviceAdminActive');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<void> openDeviceAdminSettings() async {
    await _channel.invokeMethod('openDeviceAdminSettings');
  }

  static Future<bool> isAccessibilityServiceEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isAccessibilityServiceEnabled',
      );
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (e) {}
  }

  static Future<bool> isNotificationAccessEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isNotificationAccessEnabled',
      );
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<void> openNotificationListenerSettings() async {
    try {
      await _channel.invokeMethod('openNotificationListenerSettings');
    } catch (e) {}
  }

  static Future<void> turnOffScreen() async {
    try {
      await _channel.invokeMethod('turnOffScreen');
    } catch (e) {}
  }

  static Future<void> wakeScreen() async {
    try {
      await _channel.invokeMethod('wakeScreen');
    } catch (e) {}
  }

  // ================== NEW: DYNAMIC BATTERY STREAM BRIDGE ==================
  static Stream<Map<String, dynamic>> watchBatteryInfo() {
    return _batteryStream.receiveBroadcastStream().map((event) {
      final Map<dynamic, dynamic> map = event as Map<dynamic, dynamic>;
      return {
        'level': map['level'] as int? ?? -1,
        'isCharging': map['isCharging'] as bool? ?? false,
      };
    });
  }

  // ================== NEW: LIVE NOTIFICATION FEED BRIDGE ==================
  static Stream<Map<dynamic, dynamic>> watchNotifications() {
    return _notificationStream.receiveBroadcastStream().map(
      (event) => event as Map<dynamic, dynamic>,
    );
  }

  // ================== EXISTING: INSTAGRAM REELS BLOCKING ==================

  /// Enable or disable Instagram Reels blocking
  static Future<void> enableReelsBlocking(bool enable) async {
    try {
      await _channel.invokeMethod('enableReelsBlocking', {'enable': enable});
    } catch (e) {
      print('Error enabling reels blocking: $e');
    }
  }

  /// Check if Reels blocking is currently enabled
  static Future<bool> isReelsBlockingEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isReelsBlockingEnabled',
      );
      return result ?? false;
    } catch (e) {
      print('Error checking reels blocking status: $e');
      return false;
    }
  }
}
