import 'package:flutter/services.dart';

class NotificationSettingsService {
  static const MethodChannel _channel = MethodChannel(
    'com.venapp.app/notification_settings',
  );

  static Future<void> open() =>
      _channel.invokeMethod<void>('openNotificationSettings');
}
