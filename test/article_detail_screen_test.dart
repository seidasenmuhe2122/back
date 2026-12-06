import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/screens/article_detail_screen.dart';
import 'package:royal_pro_flutter/services/article_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('renders the complete Amharic article and scrolls long content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final article = ArticleDetail.fromJson({
      'id': 42,
      'title': 'የዛሬ ዜና',
      'content': List.generate(
        24,
        (index) => '<p>አማርኛ አንቀጽ ${index + 1}</p>',
      ).join(),
      'category_name': 'ዜና',
      'source': 'የዜና ምንጭ',
      'author_name': 'ሪፖርተር',
      'published_at': '2026-11-12T12:00:00Z',
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArticleDetailScreen(
          articleId: '42',
          loadArticle: (_) async => article,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('የዛሬ ዜና'), findsNWidgets(2));
    final articleBody = List.generate(
      24,
      (index) => 'አማርኛ አንቀጽ ${index + 1}',
    ).join(' ');
    expect(find.text(articleBody), findsOneWidget);
    expect(find.text('አማርኛ አንቀጽ 1'), findsNothing);
    expect(find.text('Source: የዜና ምንጭ'), findsOneWidget);
    expect(find.text('By ሪፖርተር'), findsOneWidget);
    expect(find.text('VEN APP'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    expect(find.byIcon(Icons.stop_rounded), findsNothing);
    expect(
      find.ancestor(
        of: find.text(articleBody),
        matching: find.byType(Container),
      ),
      findsNothing,
    );
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.containsKey('recently_read_articles'), isFalse);

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final initialOffset = scroll.position.pixels;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, greaterThan(initialOffset));
    expect(find.text(articleBody), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads a Firebase article by its nonnumeric document ID', (
    tester,
  ) async {
    final article = ArticleDetail.fromJson({
      'id': 0,
      'firebase_document_id': 'legacy_news_document',
      'title': 'Published Firebase post',
      'content': '<p>This post has a nonnumeric document ID.</p>',
      'category_name': 'News',
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArticleDetailScreen(
          articleId: 'legacy_news_document',
          loadArticle: (_) async => article,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Published Firebase post'), findsNWidgets(2));
    expect(
      find.text('This post has a nonnumeric document ID.'),
      findsOneWidget,
    );
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.containsKey('recently_read_articles'), isFalse);
    expect(tester.takeException(), isNull);
  });
}
