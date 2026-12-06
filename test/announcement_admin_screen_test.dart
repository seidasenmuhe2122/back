import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/screens/firebase_announcement_management_screen.dart';
import 'package:royal_pro_flutter/screens/firebase_public_announcement_screen.dart';
import 'package:royal_pro_flutter/services/public_announcements_service.dart';

class _MemoryAnnouncementsApi extends AdminAnnouncementsApi {
  final List<AdminAnnouncement> items = [];
  int createCount = 0;

  @override
  Future<List<AdminAnnouncement>> fetchAnnouncements() async => List.of(items);

  @override
  Future<AdminAnnouncement> fetchAnnouncement(String id) async =>
      items.firstWhere((item) => item.id == id);

  @override
  Future<void> createAnnouncement({required String title, required String body,
      int? articleId, String? imageUrl, String? status, String? idempotencyKey}) async {
    createCount++;
    items.add(AdminAnnouncement(id: 'memory-${items.length + 1}', title: title,
      body: body, status: status ?? 'published', articleId: articleId,
      imageUrl: imageUrl));
  }

  @override
  Future<void> updateAnnouncement({required String id, required String title,
      required String body, required int? articleId, required String imageUrl,
      required String status}) async {
    final index = items.indexWhere((item) => item.id == id);
    items[index] = AdminAnnouncement(id: id, title: title, body: body,
      status: status, articleId: articleId, imageUrl: imageUrl);
  }

  @override
  Future<void> deleteAnnouncement(String id) async {
    items.removeWhere((item) => item.id == id);
  }
}

void main() {
  testWidgets('admin announcement list displays Firestore-backed empty state', (tester) async {
    final api = _MemoryAnnouncementsApi();
    await tester.pumpWidget(MaterialApp(home: FirebaseAnnouncementManagementScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('No announcements yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('announcement form validates title and body before calling Firestore service', (tester) async {
    final api = _MemoryAnnouncementsApi();
    await tester.pumpWidget(MaterialApp(home: FirebasePublicAnnouncementScreen(api: api)));
    await tester.tap(find.text('Publish to everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a title.'), findsOneWidget);
    expect(find.text('Enter a message.'), findsOneWidget);
    expect(api.createCount, 0);
  });

  testWidgets('announcement form validates positive article IDs', (tester) async {
    final api = _MemoryAnnouncementsApi();
    await tester.pumpWidget(MaterialApp(home: FirebasePublicAnnouncementScreen(api: api)));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Update');
    await tester.enterText(find.widgetWithText(TextFormField, 'Message'), 'A message');
    await tester.enterText(find.widgetWithText(TextFormField, 'Article ID (optional)'), '0');
    await tester.tap(find.text('Publish to everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a positive article ID.'), findsOneWidget);
    expect(api.createCount, 0);
  });
}
