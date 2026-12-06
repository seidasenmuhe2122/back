import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'public_announcements_service.dart';

class NotificationBadgeService extends ChangeNotifier {
  NotificationBadgeService({
    Stream<List<PublicAnnouncement>> Function()? watchAnnouncements,
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _watchAnnouncements =
           watchAnnouncements ?? PublicAnnouncementsService.watchAnnouncements,
       _preferencesProvider =
           preferencesProvider ?? SharedPreferences.getInstance;

  static final NotificationBadgeService instance = NotificationBadgeService();
  static const _readAnnouncementIdsKey = 'read_public_announcement_ids';

  final Stream<List<PublicAnnouncement>> Function() _watchAnnouncements;
  final Future<SharedPreferences> Function() _preferencesProvider;
  final Set<String> _readAnnouncementIds = {};

  SharedPreferences? _preferences;
  StreamSubscription<List<PublicAnnouncement>>? _subscription;
  Future<void>? _initialization;
  Set<String> _currentAnnouncementIds = {};
  int _unreadCount = 0;

  int get unreadCount => _unreadCount;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    try {
      _preferences = await _preferencesProvider();
      final savedIds = _preferences!.getStringList(_readAnnouncementIdsKey);
      if (savedIds != null) {
        _readAnnouncementIds.addAll(savedIds);
      }

      _subscription = _watchAnnouncements().listen(
        _receiveAnnouncements,
        onError: (Object error, StackTrace stackTrace) {
          developer.log(
            'Could not refresh the unread notification count.',
            name: 'NotificationBadgeService',
            error: error,
            stackTrace: stackTrace,
          );
        },
      );
    } on FirebaseException catch (error, stackTrace) {
      developer.log(
        'Could not start unread notification tracking (${error.code}).',
        name: 'NotificationBadgeService',
        error: error,
        stackTrace: stackTrace,
      );
    } on PlatformException catch (error, stackTrace) {
      developer.log(
        'Could not start unread notification tracking (${error.code}).',
        name: 'NotificationBadgeService',
        error: error,
        stackTrace: stackTrace,
      );
    } on MissingPluginException catch (error, stackTrace) {
      developer.log(
        'Could not start unread notification tracking.',
        name: 'NotificationBadgeService',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _receiveAnnouncements(List<PublicAnnouncement> announcements) {
    _currentAnnouncementIds = announcements
        .map((announcement) => announcement.id)
        .toSet();
    _updateUnreadCount();
  }

  Future<void> markRead(Iterable<PublicAnnouncement> announcements) async {
    _readAnnouncementIds.addAll(
      announcements.map((announcement) => announcement.id),
    );
    _updateUnreadCount();
    await _persistReadAnnouncementIds();
  }

  void _updateUnreadCount() {
    final unreadCount = _currentAnnouncementIds
        .difference(_readAnnouncementIds)
        .length;
    if (_unreadCount == unreadCount) return;
    _unreadCount = unreadCount;
    notifyListeners();
  }

  Future<void> _persistReadAnnouncementIds() async {
    try {
      _preferences ??= await _preferencesProvider();
      final ids = _readAnnouncementIds.toList()..sort();
      final saved = await _preferences!.setStringList(
        _readAnnouncementIdsKey,
        ids,
      );
      if (!saved) {
        developer.log(
          'Could not persist read notification IDs.',
          name: 'NotificationBadgeService',
        );
      }
    } on PlatformException catch (error, stackTrace) {
      developer.log(
        'Could not persist read notification IDs.',
        name: 'NotificationBadgeService',
        error: error,
        stackTrace: stackTrace,
      );
    } on MissingPluginException catch (error, stackTrace) {
      developer.log(
        'Could not persist read notification IDs.',
        name: 'NotificationBadgeService',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  void dispose() {
    final subscription = _subscription;
    if (subscription != null) unawaited(subscription.cancel());
    super.dispose();
  }
}
