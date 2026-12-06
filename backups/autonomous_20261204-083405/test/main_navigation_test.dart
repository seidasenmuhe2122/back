import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/main.dart';
import 'package:royal_pro_flutter/screens/bookmarks_screen.dart';
import 'package:royal_pro_flutter/screens/notifications_screen.dart';
import 'package:royal_pro_flutter/screens/settings_screen.dart';
import 'package:royal_pro_flutter/services/ad_settings_service.dart';
import 'package:royal_pro_flutter/services/bookmark_service.dart';
import 'package:royal_pro_flutter/services/font_size_service.dart';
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

  testWidgets('main tabs preserve Home state and open the real inbox state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MainNavigationScreen(
          adSettings: const AdSettings(),
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          firebaseInitializationPending: true,
          locale: const Locale('en'),
          fontSize: ArticleFontSize.medium,
          onLanguageChanged: (_) async {},
          onFontSizeChanged: (_) {},
          loadAnnouncements: () async => const [],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('VEN APP'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );

    await tester.enterText(find.byType(TextField).first, 'keep this search');
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Bookmark'),
      ),
    );
    await tester.pump();
    expect(find.byType(BookmarksScreen), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    await BookmarkService.toggleBookmark(
      articleId: 987654321,
      title: 'Navigation test bookmark',
      summary: 'A real local bookmark for the navigation test.',
      categoryName: 'Test',
      imageUrl: 'https://images.example.test/bookmark.jpg',
      publisherName: 'VEN News',
      publishedAt: DateTime.utc(2026, 11, 12),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pump();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Home'),
      ),
    );
    await tester.pump();
    expect(find.text('keep this search'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Bookmark'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Navigation test bookmark'), findsOneWidget);
    expect(find.byType(ArticleImage), findsOneWidget);
    await BookmarkService.removeBookmark(987654321);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Home'),
      ),
    );
    await tester.pump();

    final notificationButtonFinder = find.ancestor(
      of: find.byTooltip('Notifications'),
      matching: find.byType(IconButton),
    );
    final notificationButton = tester.widget<IconButton>(
      notificationButtonFinder,
    );
    expect(notificationButton.onPressed, isNotNull);
    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    await tester.pumpAndSettle();
    expect(
      find.byType(NotificationsScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('No public announcements yet.', skipOffstage: false),
      findsOneWidget,
    );
  });
}
