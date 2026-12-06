import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/notification_badge_service.dart';
import 'package:royal_pro_flutter/services/public_announcements_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

PublicAnnouncement _announcement(String id) => PublicAnnouncement(
  id: id,
  title: 'Announcement $id',
  body: 'Notification body',
  publishedAt: DateTime.utc(2026, 12, 6),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'counts unseen announcements and clears them when the inbox is read',
    () async {
      final announcements =
          StreamController<List<PublicAnnouncement>>.broadcast(sync: true);
      final service = NotificationBadgeService(
        watchAnnouncements: () => announcements.stream,
      );
      await service.initialize();

      final first = _announcement('first');
      announcements.add([first]);
      expect(service.unreadCount, 1);

      await service.markRead([first]);
      expect(service.unreadCount, 0);

      announcements.add([first, _announcement('second')]);
      expect(service.unreadCount, 1);

      service.dispose();
      await announcements.close();
    },
  );

  test('preserves read IDs and counts new notices after restart', () async {
    final firstAnnouncements =
        StreamController<List<PublicAnnouncement>>.broadcast(sync: true);
    final firstService = NotificationBadgeService(
      watchAnnouncements: () => firstAnnouncements.stream,
    );
    await firstService.initialize();
    final first = _announcement('first');
    firstAnnouncements.add([first]);
    await firstService.markRead([first]);
    firstService.dispose();
    await firstAnnouncements.close();

    final nextAnnouncements =
        StreamController<List<PublicAnnouncement>>.broadcast(sync: true);
    final nextService = NotificationBadgeService(
      watchAnnouncements: () => nextAnnouncements.stream,
    );
    await nextService.initialize();
    nextAnnouncements.add([first, _announcement('second')]);

    expect(nextService.unreadCount, 1);

    nextService.dispose();
    await nextAnnouncements.close();
  });
}
