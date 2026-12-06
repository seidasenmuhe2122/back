import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:royal_pro_flutter/main.dart' as app;
import 'package:royal_pro_flutter/screens/bookmarks_screen.dart';
import 'package:royal_pro_flutter/services/bookmark_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opens public home and saves/removes a local bookmark', (
    tester,
  ) async {
    app.main();
    for (
      var attempt = 0;
      attempt < 15 && find.byType(app.HomeScreen).evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(find.byType(app.HomeScreen), findsOneWidget);
    expect(find.text('VEN APP'), findsOneWidget);
    final bookmarkTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Bookmark'),
    );
    expect(bookmarkTab, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
      findsOneWidget,
    );
    expect(find.text('Sign In'), findsNothing);
    expect(find.text('Register'), findsNothing);
    expect(find.text('Create Account'), findsNothing);

    final bookmarkedIds = await BookmarkService.getBookmarkedIds();
    var articleId =
        1000000000 + DateTime.now().millisecondsSinceEpoch % 1000000000;
    while (bookmarkedIds.contains(articleId)) {
      articleId = articleId == 1999999999 ? 1000000000 : articleId + 1;
    }

    final title = 'Device smoke bookmark $articleId';
    var bookmarkExists = false;
    try {
      await BookmarkService.toggleBookmark(
        articleId: articleId,
        title: title,
        summary: 'Temporary local-storage smoke-test record.',
        categoryName: 'Smoke Test',
      );
      bookmarkExists = true;

      expect(await BookmarkService.isBookmarked(articleId), isTrue);
      expect(
        (await BookmarkService.getBookmarks()).any(
          (bookmark) => bookmark.id == articleId && bookmark.title == title,
        ),
        isTrue,
      );

      await tester.tap(bookmarkTab);
      await tester.pumpAndSettle();
      expect(find.byType(BookmarksScreen), findsOneWidget);
      expect(find.text(title), findsOneWidget);

      final bookmarkCard = find.ancestor(
        of: find.text(title),
        matching: find.byType(Card),
      );
      await tester.tap(
        find.descendant(
          of: bookmarkCard,
          matching: find.byIcon(Icons.delete_outline),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(await BookmarkService.isBookmarked(articleId), isFalse);
      bookmarkExists = false;
    } finally {
      if (bookmarkExists) {
        await BookmarkService.removeBookmark(articleId);
      }
    }
  });
}
