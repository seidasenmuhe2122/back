import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/screens/notifications_screen.dart';
import 'package:royal_pro_flutter/services/public_announcements_service.dart';

void main() {
  testWidgets('shows only server items with date and article destination', (
    tester,
  ) async {
    int? openedArticleId;
    List<PublicAnnouncement>? loadedAnnouncements;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          onAnnouncementsLoaded: (announcements) =>
              loadedAnnouncements = announcements,
          loadAnnouncements: () async => [
            PublicAnnouncement(
              id: 'notice-8',
              title: 'Published article',
              body: 'Read this update.',
              articleId: 321,
              publishedAt: DateTime(2026, 11, 6, 8, 15),
            ),
          ],
          onOpenArticle: (id) => openedArticleId = id,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Published article'), findsOneWidget);
    expect(find.text('Read this update.'), findsOneWidget);
    expect(find.textContaining('2026'), findsOneWidget);
    expect(loadedAnnouncements, hasLength(1));
    await tester.tap(find.text('Published article'));
    expect(openedArticleId, 321);
  });

  testWidgets('shows an honest empty state when no announcements exist', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(loadAnnouncements: () async => const []),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No public announcements yet.'), findsOneWidget);
    expect(find.text('Sample notification'), findsNothing);
  });

  testWidgets('shows retry when Firebase cannot load announcements', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          loadAnnouncements: () async => throw Exception('network unavailable'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Announcements could not be loaded.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
