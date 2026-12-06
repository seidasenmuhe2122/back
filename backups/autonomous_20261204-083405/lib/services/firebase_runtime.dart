import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';

class FirebaseRuntime {
  FirebaseRuntime._();

  static const Duration _initializationTimeout = Duration(seconds: 15);
  static Future<void>? _initialization;

  static Future<void> initialize({bool required = false}) {
    if (!required && !AppConfig.firebaseInitializationEnabled) {
      return Future<void>.value();
    }
    final existing = _initialization;
    if (existing != null) return existing;

    late final Future<void> initialization;
    initialization = _initialize().timeout(_initializationTimeout).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      if (identical(_initialization, initialization)) {
        _initialization = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _initialization = initialization;
    return initialization;
  }

  static Future<void> _initialize() async {
    await Firebase.initializeApp();
    if (!kIsWeb && kReleaseMode) {
      if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: const AndroidPlayIntegrityProvider(),
          providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
        );
      }
    }
    if (!AppConfig.firebaseEmulatorsEnabled) return;
    if (!kDebugMode) {
      throw StateError(
        'Firebase emulators are available only in debug builds.',
      );
    }

    final host = AppConfig.firebaseEmulatorHost.trim();
    if (host.isEmpty || host.contains('://') || host.contains('/')) {
      throw StateError('FIREBASE_EMULATOR_HOST must be a host name or IP.');
    }

    FirebaseAuth.instance.useAuthEmulator(
      host,
      AppConfig.firebaseAuthEmulatorPort,
    );
    FirebaseFirestore.instance.useFirestoreEmulator(
      host,
      AppConfig.firebaseFirestoreEmulatorPort,
    );
  }
}
