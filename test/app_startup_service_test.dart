import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:royal_pro_flutter/services/app_startup_service.dart';

void main() {
  test(
    'runs optional startup tasks without holding the Home render path',
    () async {
      final consent = Completer<bool>();
      final deepLinks = Completer<void>();
      final locale = Completer<Locale>();
      final startup = AppStartupService(
        initializeConsent: () => consent.future,
        initializeDeepLinks: () => deepLinks.future,
        loadLocale: () => locale.future,
        onConsentInitialized: (_) {},
        onLocaleLoaded: (_) {},
      );
      var startupCompleted = false;

      unawaited(
        startup.initialize().then((_) {
          startupCompleted = true;
        }),
      );
      await Future<void>.delayed(Duration.zero);

      expect(startupCompleted, isFalse);
      consent.complete(false);
      deepLinks.complete();
      locale.complete(const Locale('en'));
      await startup.initialize();

      expect(startupCompleted, isTrue);
    },
  );

  test('logs and contains consent initialization failures', () async {
    final startup = AppStartupService(
      initializeConsent: () async => throw StateError('consent failed'),
      initializeDeepLinks: () async {},
      loadLocale: () async => const Locale('en'),
      onConsentInitialized: (_) {},
      onLocaleLoaded: (_) {},
    );

    await startup.initialize();
  });

  test('does not initialize optional services more than once', () async {
    var initializationCount = 0;
    final startup = AppStartupService(
      initializeConsent: () async {
        initializationCount++;
        return false;
      },
      initializeDeepLinks: () async {},
      loadLocale: () async => const Locale('en'),
      onConsentInitialized: (_) {},
      onLocaleLoaded: (_) {},
    );

    await Future.wait([startup.initialize(), startup.initialize()]);

    expect(initializationCount, 1);
  });
}
