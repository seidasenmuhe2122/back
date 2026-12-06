import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/screens/article_detail_screen.dart';
import 'package:royal_pro_flutter/services/article_service.dart';
import 'package:royal_pro_flutter/services/tts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ignores TTS completion during and after widget disposal', (
    tester,
  ) async {
    final tts = _FakeTtsController();

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArticleDetailScreen(articleId: 'invalid', ttsService: tts),
      ),
    );

    final completionHandler = tts.capturedCompletionHandler;
    expect(completionHandler, isNotNull);
    tts.completeWhenHandlerCleared = true;

    await tester.pumpWidget(const SizedBox.shrink());

    expect(() => completionHandler!(), returnsNormally);
    expect(tts.disposeCalled, isTrue);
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
          ttsService: _FakeTtsController(),
          loadArticle: (_) async => article,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('የዛሬ ዜና'), findsNWidgets(2));
    expect(find.text('አማርኛ አንቀጽ 1'), findsOneWidget);
    expect(find.text('Source: የዜና ምንጭ'), findsOneWidget);
    expect(find.text('By ሪፖርተር'), findsOneWidget);
    expect(find.text('VEN APP'), findsOneWidget);

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final initialOffset = scroll.position.pixels;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, greaterThan(initialOffset));
    expect(find.text('አማርኛ አንቀጽ 24'), findsOneWidget);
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
          ttsService: _FakeTtsController(),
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
    expect(tester.takeException(), isNull);
  });
}

class _FakeTtsController implements TtsController {
  void Function()? completionHandler;
  void Function()? capturedCompletionHandler;
  bool completeWhenHandlerCleared = false;
  bool disposeCalled = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  void setCompletionHandler(void Function()? handler) {
    if (handler != null) {
      capturedCompletionHandler = handler;
    } else if (completeWhenHandlerCleared) {
      capturedCompletionHandler?.call();
    }
    completionHandler = handler;
  }

  @override
  void setProgressHandler(
    void Function(String text, int start, int end, String word)? handler,
  ) {}

  @override
  Future<void> dispose() async {
    disposeCalled = true;
  }
}
