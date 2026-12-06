import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/l10n/app_localizations.dart';
import 'package:royal_pro_flutter/screens/admin_login_screen.dart';
import 'package:royal_pro_flutter/screens/settings_screen.dart';
import 'package:royal_pro_flutter/services/font_size_service.dart';

void main() {
  testWidgets('Settings keeps admin sign-in unavailable in an unconfigured debug build', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SettingsScreen(
        locale: const Locale('en'), fontSize: ArticleFontSize.medium,
        themeMode: ThemeMode.system, onLanguageChanged: (_) async {},
        onFontSizeChanged: (_) {}, onThemeModeChanged: (_) async {},
      ),
    ));
    await tester.scrollUntilVisible(find.text('Administrator sign-in'), 300,
        scrollable: find.byType(Scrollable));
    await tester.tap(find.text('Administrator sign-in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Admin Dashboard'), findsOneWidget);
    expect(find.textContaining('Admin sign-in is unavailable'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('Admin Login remains unavailable when no Firebase emulator or dev profile is configured', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AdminLoginScreen(baseUrl: null)));
    expect(find.text('Admin Login'), findsNWidgets(2));
    expect(find.textContaining('Admin sign-in is unavailable'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
