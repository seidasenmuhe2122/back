import 'dart:async';

import 'package:flutter/widgets.dart';

class AppStartupService {
  AppStartupService({
    required this.initializeConsent,
    required this.initializeDeepLinks,
    required this.loadLocale,
    required this.onConsentInitialized,
    required this.onLocaleLoaded,
  });

  final Future<bool> Function() initializeConsent;
  final Future<void> Function() initializeDeepLinks;
  final Future<Locale> Function() loadLocale;
  final FutureOr<void> Function(bool) onConsentInitialized;
  final FutureOr<void> Function(Locale) onLocaleLoaded;

  Future<void>? _initialization;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    await Future.wait([
      _runTask<bool>('Consent', initializeConsent, onConsentInitialized),
      _runTask<void>('Deep-link', initializeDeepLinks),
      _runTask<Locale>('Saved-language', loadLocale, onLocaleLoaded),
    ]);
  }

  Future<void> _runTask<T>(
    String name,
    Future<T> Function() task, [
    FutureOr<void> Function(T)? onSuccess,
  ]) async {
    try {
      final result = await task();
      await onSuccess?.call(result);
    } catch (error) {
      debugPrint('$name startup initialization failed: $error');
    }
  }
}
