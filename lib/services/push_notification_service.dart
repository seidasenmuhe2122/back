import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class PushNotificationSetupException implements Exception {
  const PushNotificationSetupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();
  static const _enabledPreference = 'push_notifications_enabled';
  static const _topic = 'all';
  static const _channelId = 'news_updates_v2';
  static const _channelName = 'News updates';
  static const _maxImageBytes = 1024 * 1024;
  static const _imageTimeout = Duration(seconds: 5);

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _articleOpens =
      StreamController<String>.broadcast();
  final StreamController<bool> _configurationChanges =
      StreamController<bool>.broadcast();

  FirebaseMessaging? _messaging;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  bool _initialized = false;
  String? initialArticleId;

  bool get isConfigured => _messaging != null;
  Stream<String> get articleOpens => _articleOpens.stream;
  Stream<bool> get configurationChanges => _configurationChanges.stream;

  Future<bool> get isEnabled async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_enabledPreference) ?? false;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    if (Firebase.apps.isEmpty) {
      developer.log(
        'Push notifications are unavailable because Firebase is not initialized.',
        name: 'PushNotificationService',
      );
      _configurationChanges.add(false);
      return;
    }

    try {
      await _localNotifications.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: _handleLocalNotificationResponse,
      );
      final androidNotifications = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidNotifications?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Public article and announcement updates.',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );

      _messaging = FirebaseMessaging.instance;
      await _messaging!.setAutoInitEnabled(false);
      _foregroundSubscription = FirebaseMessaging.onMessage.listen((message) {
        unawaited(_showForegroundMessage(message));
      });
      _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleRemoteMessage,
      );

      final preferences = await SharedPreferences.getInstance();
      if (preferences.getBool(_enabledPreference) == true) {
        try {
          final settings = await _messaging!.getNotificationSettings();
          if (_isAuthorized(settings.authorizationStatus)) {
            await _messaging!.setAutoInitEnabled(true);
            await _messaging!.subscribeToTopic(_topic);
          } else {
            await preferences.setBool(_enabledPreference, false);
          }
        } on FirebaseException catch (error) {
          developer.log(
            'Could not restore the notification topic subscription (${error.code}).',
            name: 'PushNotificationService',
          );
        }
      }

      final initialMessage = await _messaging!.getInitialMessage();
      if (initialMessage != null) {
        initialArticleId = _articleIdFromData(initialMessage.data);
      }
      final launchDetails = await _localNotifications
          .getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        initialArticleId ??= _articleIdFromPayload(
          launchDetails?.notificationResponse?.payload,
        );
      }
      _initialized = true;
      _configurationChanges.add(true);
    } on FirebaseException catch (error) {
      await _cancelMessagingSubscriptions();
      _messaging = null;
      _configurationChanges.add(false);
      developer.log(
        'Push notification setup failed (${error.code}).',
        name: 'PushNotificationService',
      );
    } on PlatformException catch (error) {
      await _cancelMessagingSubscriptions();
      _messaging = null;
      _configurationChanges.add(false);
      developer.log(
        'Push notification setup failed (${error.code}).',
        name: 'PushNotificationService',
      );
    }
  }

  Future<bool> setEnabled(bool enabled) async {
    final messaging = _messaging;
    if (messaging == null) {
      throw const PushNotificationSetupException(
        'Firebase configuration is required to enable notifications.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    try {
      if (enabled) {
        final settings = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (!_isAuthorized(settings.authorizationStatus)) {
          await preferences.setBool(_enabledPreference, false);
          return false;
        }
        await messaging.setAutoInitEnabled(true);
        await messaging.subscribeToTopic(_topic);
      } else {
        await messaging.unsubscribeFromTopic(_topic);
        await messaging.setAutoInitEnabled(false);
      }
    } on FirebaseException catch (error) {
      if (enabled) {
        try {
          await messaging.setAutoInitEnabled(false);
        } on FirebaseException catch (disableError) {
          developer.log(
            'Could not disable FCM auto-initialization (${disableError.code}).',
            name: 'PushNotificationService',
          );
        }
      }
      throw PushNotificationSetupException(
        'Notification settings could not be updated (${error.code}).',
      );
    } on PlatformException catch (error) {
      if (enabled) {
        try {
          await messaging.setAutoInitEnabled(false);
        } on FirebaseException catch (disableError) {
          developer.log(
            'Could not disable FCM auto-initialization (${disableError.code}).',
            name: 'PushNotificationService',
          );
        } on PlatformException catch (disableError) {
          developer.log(
            'Could not disable FCM auto-initialization (${disableError.code}).',
            name: 'PushNotificationService',
          );
        }
      }
      throw PushNotificationSetupException(
        'Notification settings could not be updated (${error.code}).',
      );
    }

    await preferences.setBool(_enabledPreference, enabled);
    return true;
  }

  bool _isAuthorized(AuthorizationStatus status) {
    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    final remoteNotification = message.notification;
    if (remoteNotification == null) return;

    final notificationId =
        (message.messageId?.hashCode ?? DateTime.now().microsecondsSinceEpoch) &
        0x7fffffff;
    final payload = jsonEncode(message.data);
    final displayed = await _showLocalNotification(
      notificationId: notificationId,
      title: remoteNotification.title,
      body: remoteNotification.body,
      payload: payload,
    );
    if (!displayed) return;
    if (!Platform.isAndroid) return;

    AndroidBitmap<Object>? image;
    try {
      image = await _loadImage(remoteNotification.android?.imageUrl);
    } on IOException {
      developer.log('Could not download notification image.');
    } on http.ClientException {
      developer.log('Could not download notification image.');
    } on TimeoutException {
      developer.log('Notification image download timed out.');
    } on PlatformException {
      developer.log('Could not display notification image.');
    }
    if (image == null) return;

    final styleInformation = BigPictureStyleInformation(
      image,
      contentTitle: remoteNotification.title,
      summaryText: remoteNotification.body,
      hideExpandedLargeIcon: true,
    );
    await _showLocalNotification(
      notificationId: notificationId,
      title: remoteNotification.title,
      body: remoteNotification.body,
      payload: payload,
      styleInformation: styleInformation,
    );
  }

  Future<bool> _showLocalNotification({
    required int notificationId,
    required String? title,
    required String? body,
    required String payload,
    StyleInformation? styleInformation,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Public article and announcement updates.',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        channelShowBadge: true,
        onlyAlertOnce: true,
        styleInformation: styleInformation,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
    try {
      await _localNotifications.show(
        notificationId,
        title,
        body,
        details,
        payload: payload,
      );
      return true;
    } on PlatformException {
      developer.log('Could not display the foreground notification.');
      return false;
    }
  }

  Future<AndroidBitmap<Object>?> _loadImage(String? imageUrl) async {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    final uri = Uri.tryParse(imageUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;

    final client = http.Client();
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await client.send(request).timeout(_imageTimeout);
      final contentType = response.headers['content-type']?.split(';').first;
      final contentLength = int.tryParse(
        response.headers['content-length'] ?? '',
      );
      if (response.statusCode != 200 ||
          contentType == null ||
          !contentType.toLowerCase().startsWith('image/') ||
          (contentLength != null && contentLength > _maxImageBytes)) {
        return null;
      }

      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(_imageTimeout)) {
        if (bytes.length + chunk.length > _maxImageBytes) return null;
        bytes.add(chunk);
      }
      if (bytes.length == 0) return null;
      return ByteArrayAndroidBitmap(bytes.takeBytes());
    } finally {
      client.close();
    }
  }

  void _handleRemoteMessage(RemoteMessage message) {
    final articleId = _articleIdFromData(message.data);
    if (articleId != null) _articleOpens.add(articleId);
  }

  void _handleLocalNotificationResponse(NotificationResponse response) {
    final articleId = _articleIdFromPayload(response.payload);
    if (articleId != null) _articleOpens.add(articleId);
  }

  String? _articleIdFromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        return _articleIdFromData(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      developer.log('Ignoring notification with malformed navigation data.');
    }
    return null;
  }

  String? _articleIdFromData(Map<String, dynamic> data) {
    final articleId = int.tryParse(data['article_id']?.toString() ?? '');
    return articleId != null && articleId > 0 ? articleId.toString() : null;
  }

  Future<void> _cancelMessagingSubscriptions() async {
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    _foregroundSubscription = null;
    _openedSubscription = null;
  }
}
