import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/config/app_config.dart';

void main() {
  test(
    'Firebase Auth Emulator is restricted to explicitly enabled debug builds',
    () {
      expect(
        AppConfig.firebaseEmulatorsEnabledForBuild(
          isDebugBuild: true,
          requested: true,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseEmulatorsEnabledForBuild(
          isDebugBuild: true,
          requested: false,
        ),
        isFalse,
      );
      expect(
        AppConfig.firebaseEmulatorsEnabledForBuild(
          isDebugBuild: false,
          requested: true,
        ),
        isFalse,
      );
    },
  );

  test(
    'Android emulator default Auth host uses the standard bridge address',
    () {
      expect(AppConfig.firebaseEmulatorHost, '10.0.2.2');
      expect(AppConfig.firebaseAuthEmulatorPort, 9099);
    },
  );

  test(
    'release uses production Firebase and debug needs explicit emulator mode',
    () {
      expect(
        AppConfig.firebaseBackendEnabledForBuild(
          isDebugBuild: false,
          emulatorsEnabled: false,
          productionBackendEnabled: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseBackendEnabledForBuild(
          isDebugBuild: true,
          emulatorsEnabled: false,
          productionBackendEnabled: true,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseBackendEnabledForBuild(
          isDebugBuild: false,
          emulatorsEnabled: false,
          productionBackendEnabled: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseBackendEnabledForBuild(
          isDebugBuild: true,
          emulatorsEnabled: true,
          productionBackendEnabled: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseBackendEnabledForBuild(
          isDebugBuild: true,
          emulatorsEnabled: false,
          productionBackendEnabled: false,
        ),
        isFalse,
      );
    },
  );

  test(
    'Firebase initializes when either Firebase backend or News is enabled',
    () {
      expect(
        AppConfig.firebaseInitializationEnabledForBuild(
          backendEnabled: false,
          newsEnabled: false,
        ),
        isFalse,
      );
      expect(
        AppConfig.firebaseInitializationEnabledForBuild(
          backendEnabled: true,
          newsEnabled: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.firebaseInitializationEnabledForBuild(
          backendEnabled: false,
          newsEnabled: true,
        ),
        isTrue,
      );
      expect(AppConfig.firebaseInitializationEnabled, isTrue);
    },
  );

  test('validates the notification gateway URL and keeps application API disabled', () {
    expect(
      AppConfig.validatedApiBaseUrl(
        ' https://api.example.test/ ',
        releaseBuild: true,
      ),
      'https://api.example.test',
    );
    expect(
      AppConfig.validatedApiBaseUrl(
        'https://api.example.test',
        releaseBuild: false,
      ),
      'https://api.example.test',
    );
    expect(
      () => AppConfig.validatedApiBaseUrl(
        'http://api.example.test',
        releaseBuild: true,
      ),
      throwsStateError,
    );
    expect(
      () =>
          AppConfig.validatedApiBaseUrl('api.example.test', releaseBuild: true),
      throwsStateError,
    );
    for (final localUrl in [
      'https://localhost:8000',
      'https://10.245.5.213:8000',
      'https://10.0.2.2:9099',
      'https://[::1]:8000',
      'https://999.999.999.999',
    ]) {
      expect(
        () => AppConfig.validatedApiBaseUrl(localUrl, releaseBuild: true),
        throwsStateError,
      );
    }
    for (final invalidUrl in [
      'https://user@api.example.test',
      'https://user:password@api.example.test',
      'https://api.example.test?token=secret',
      'https://api.example.test#fragment',
    ]) {
      expect(
        () => AppConfig.validatedApiBaseUrl(invalidUrl, releaseBuild: false),
        throwsStateError,
      );
    }
    expect(
      AppConfig.validatedApiBaseUrl(
        'https://ven-app.onrender.com',
        releaseBuild: true,
      ),
      isNull,
    );
    expect(AppConfig.apiBaseUrlOrNull, isNull);
    expect(() => AppConfig.apiBaseUrl, throwsStateError);
    expect(
      AppConfig.validatedAdminApiBaseUrl(
        'https://back-p9qu.onrender.com',
        releaseBuild: true,
      ),
      'https://back-p9qu.onrender.com',
    );
    expect(
      () => AppConfig.validatedAdminApiBaseUrl(
        'https://ven-app.onrender.com',
        releaseBuild: true,
      ),
      throwsStateError,
    );
    expect(
      () => AppConfig.validatedAdminApiBaseUrl(
        'https://ven-app-4g3p.onrender.com',
        releaseBuild: true,
      ),
      throwsStateError,
    );
    expect(
      () => AppConfig.validatedAdminApiBaseUrl(
        'https://attacker.example',
        releaseBuild: true,
      ),
      throwsStateError,
    );
  });

  test('public news uses Firebase content as the canonical source', () {
    expect(AppConfig.firebaseNewsEnabled, isTrue);
    expect(AppConfig.adminApiBaseUrl, 'https://back-p9qu.onrender.com');
    expect(AppConfig.apiBaseUrlOrNull, isNull);
    expect(
      AppConfig.validatedApiBaseUrl(
        'https://api.onrender.com',
        releaseBuild: true,
        allowRenderHost: true,
      ),
      'https://api.onrender.com',
    );
  });

  test('public policy links use the configured HTTPS website', () {
    expect(
      AppConfig.publicPageUri('/privacy-policy/').toString(),
      'https://ven-app-eefd2.web.app/privacy-policy/',
    );
    expect(
      AppConfig.publicPageUri('/account-deletion/').toString(),
      'https://ven-app-eefd2.web.app/account-deletion/',
    );
  });
}
