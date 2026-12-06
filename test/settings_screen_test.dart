import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/screens/settings_screen.dart';
import 'package:royal_pro_flutter/screens/settings_detail_screens.dart';
import 'package:royal_pro_flutter/services/ad_settings_service.dart';
import 'package:royal_pro_flutter/services/font_size_service.dart';

const _urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SettingsScreen buildSettings({
    ThemeMode themeMode = ThemeMode.system,
    Future<void> Function(ThemeMode)? onThemeModeChanged,
    VoidCallback? onOpenAnnouncements,
  }) => SettingsScreen(
    locale: const Locale('en'),
    fontSize: ArticleFontSize.medium,
    themeMode: themeMode,
    onLanguageChanged: (_) async {},
    onFontSizeChanged: (_) {},
    onThemeModeChanged: onThemeModeChanged ?? (_) async {},
    onOpenAnnouncements: onOpenAnnouncements,
  );

  Future<void> pumpSettings(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    );
    await tester.pump();
  }

  testWidgets('theme cards select all three modes accessibly', (tester) async {
    ThemeMode? selected;
    await pumpSettings(
      tester,
      buildSettings(onThemeModeChanged: (mode) async => selected = mode),
    );

    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(selected, ThemeMode.dark);

    await tester.tap(find.text('Light'));
    await tester.pump();
    expect(selected, ThemeMode.light);

    await tester.tap(find.text('System'));
    await tester.pump();
    expect(selected, ThemeMode.system);
  });

  testWidgets('small screens render the appearance selector without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpSettings(tester, buildSettings());

    expect(tester.takeException(), isNull);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
  });

  testWidgets('home returns to the existing public browsing route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => buildSettings()),
                ),
                child: const Text('Open settings'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('Open settings'), findsOneWidget);
  });

  testWidgets('Notifications opens published announcements in the app', (
    tester,
  ) async {
    var openedAnnouncements = false;

    await pumpSettings(
      tester,
      buildSettings(onOpenAnnouncements: () => openedAnnouncements = true),
    );
    await tester.tap(find.text('Notifications'));
    await tester.pump();

    expect(openedAnnouncements, isTrue);
    expect(find.text('Open your device notification settings'), findsNothing);
  });

  testWidgets('About shows the app identity and retrieved version/build', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'VEN APP',
      packageName: 'com.venapp.app',
      version: '2.4.1',
      buildNumber: '37',
      buildSignature: '',
    );

    await pumpSettings(tester, buildSettings());
    await tester.scrollUntilVisible(
      find.text('About VEN APP'),
      240,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.text('About VEN APP'));
    await tester.pumpAndSettle();

    expect(find.text('VEN APP'), findsOneWidget);
    expect(find.text('2.4.1'), findsOneWidget);
    expect(find.text('37'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('Contact shows the verified support address and action', (
    tester,
  ) async {
    var contacted = false;
    await pumpSettings(
      tester,
      MaterialApp(home: ContactScreen(onEmailTap: () => contacted = true)),
    );

    expect(find.text('xiosnipers12@gmail.com'), findsOneWidget);
    await tester.tap(find.text('Email support'));
    expect(contacted, isTrue);
  });

  testWidgets('Contact action opens the verified email address', (
    tester,
  ) async {
    String? openedUrl;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_urlLauncherChannel, (call) async {
          if (call.method == 'launch') {
            openedUrl = call.arguments['url'] as String?;
          }
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_urlLauncherChannel, null),
    );

    await pumpSettings(tester, buildSettings());
    await tester.scrollUntilVisible(
      find.text('Contact'),
      240,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.text('Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email support'));
    await tester.pumpAndSettle();

    expect(openedUrl, 'mailto:xiosnipers12@gmail.com');
  });

  testWidgets(
    'Privacy opens in-app and unverified Terms content stays unavailable',
    (tester) async {
      await pumpSettings(tester, buildSettings());
      await tester.scrollUntilVisible(
        find.text('Privacy Policy'),
        260,
        scrollable: find.byType(Scrollable),
      );
      await tester.ensureVisible(find.text('Privacy Policy'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Terms of Service'), findsOneWidget);
      expect(find.text('Register'), findsNothing);
      expect(find.text('Delete Account'), findsNothing);
      expect(find.text('Manage Ad Choices'), findsNothing);
      expect(find.text('Advertising Settings'), findsNothing);

      final termsTile = tester.widget<ListTile>(
        find.ancestor(
          of: find.text('Terms of Service'),
          matching: find.byType(ListTile),
        ),
      );
      expect(termsTile.onTap, isNull);

      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(
        find.text('Information handled by the mobile app'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Terms opens only when published text is available', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      SettingsScreen(
        locale: const Locale('en'),
        fontSize: ArticleFontSize.medium,
        themeMode: ThemeMode.system,
        onLanguageChanged: (_) async {},
        onFontSizeChanged: (_) {},
        onThemeModeChanged: (_) async {},
        adSettings: const AdSettings(
          termsContent: '<p>Terms supplied by the publisher.</p>',
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Terms of Service'),
      260,
      scrollable: find.byType(Scrollable),
    );
    await tester.ensureVisible(find.text('Terms of Service'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terms of Service'));
    await tester.pumpAndSettle();

    expect(find.text('Terms supplied by the publisher.'), findsOneWidget);
  });
}
