import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/main.dart';
import 'package:royal_pro_flutter/services/ad_settings_service.dart';
import 'package:royal_pro_flutter/services/font_size_service.dart';
import 'package:royal_pro_flutter/services/reading_history_service.dart';
import 'package:royal_pro_flutter/widgets/article_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _connectivityEvents = EventChannel(
  'dev.fluttercommunity.plus/connectivity_status',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
          _connectivityEvents,
          MockStreamHandler.inline(onListen: (_, __) {}),
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(_connectivityEvents, null);
  });

  testWidgets('cached public Home content appears while Firebase is pending', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'cached_articles_all_',
      '[{"id":42,"title":"Cached article ዜና is available",'
          '"slug":"cached-article","summary":"Available before Firebase is ready.",'
          '"category_name":"News","status":"published","views_count":0,'
          '"read_time_minutes":1,"image_url":"https://images.example.test/cached.jpg",'
          '"publisher":"VEN News","published_at":"2026-11-12T12:00:00Z"}]',
    );
    await ReadingHistoryService.saveReadArticle(
      articleId: '42',
      title: 'Cached history image',
      summary: 'Stored article summary.',
      imageUrl: 'https://images.example.test/history.jpg',
      publisherName: 'VEN News',
      publishedAt: DateTime.utc(2026, 11, 12),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(
          adSettings: const AdSettings(),
          firebaseInitializationPending: true,
          locale: const Locale('en'),
          fontSize: ArticleFontSize.medium,
          themeMode: ThemeMode.system,
          onLanguageChanged: (_) async {},
          onFontSizeChanged: (_) {},
          onThemeModeChanged: (_) async {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Cached article ዜና is available'), findsOneWidget);
    expect(find.byType(ArticleImage), findsNWidgets(2));
    expect(find.text('VEN News'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Search by article name or code...'), findsOneWidget);
  });

  testWidgets(
    'Home remains usable with no cached articles while Firebase waits',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: HomeScreen(
            adSettings: const AdSettings(),
            firebaseInitializationPending: true,
            locale: const Locale('en'),
            fontSize: ArticleFontSize.medium,
            themeMode: ThemeMode.system,
            onLanguageChanged: (_) async {},
            onFontSizeChanged: (_) {},
            onThemeModeChanged: (_) async {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('Search by article name or code...'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(
        find.text('News is loading. Please try again shortly.'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );
}
