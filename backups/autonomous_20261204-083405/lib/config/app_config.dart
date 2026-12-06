import 'package:flutter/foundation.dart';

class AppConfig {
  static const bool firebaseProductionBackendEnabled = bool.fromEnvironment(
    'FIREBASE_PRODUCTION_BACKEND_ENABLED',
    defaultValue: false,
  );
  static const bool firebaseNewsEnabled = true;
  static bool firebaseInitializationEnabledForBuild({
    required bool backendEnabled,
    required bool newsEnabled,
  }) => backendEnabled || newsEnabled;

  static final bool firebaseInitializationEnabled =
      firebaseInitializationEnabledForBuild(
        backendEnabled: firebaseBackendEnabled,
        newsEnabled: firebaseNewsEnabled,
      );

  static bool firebaseEmulatorsEnabledForBuild({
    required bool isDebugBuild,
    required bool requested,
  }) => isDebugBuild && requested;
  static final bool firebaseEmulatorsEnabled = firebaseEmulatorsEnabledForBuild(
    isDebugBuild: kDebugMode,
    requested: const bool.fromEnvironment(
      'USE_FIREBASE_EMULATORS',
      defaultValue: false,
    ),
  );
  static const String firebaseEmulatorHost = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  static const int firebaseAuthEmulatorPort = int.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );
  static const int firebaseFirestoreEmulatorPort = int.fromEnvironment(
    'FIREBASE_FIRESTORE_EMULATOR_PORT',
    defaultValue: 8080,
  );
  static bool firebaseBackendEnabledForBuild({
    required bool isDebugBuild,
    required bool emulatorsEnabled,
    required bool productionBackendEnabled,
  }) => !isDebugBuild || emulatorsEnabled || productionBackendEnabled;
  static final bool firebaseBackendEnabled = firebaseBackendEnabledForBuild(
    isDebugBuild: kDebugMode,
    emulatorsEnabled: firebaseEmulatorsEnabled,
    productionBackendEnabled: firebaseProductionBackendEnabled,
  );
  static const bool firebaseAuthPilotEnabled =
      bool.fromEnvironment(
        'FIREBASE_AUTH_PILOT_ENABLED',
        defaultValue: false,
      ) &&
      !kReleaseMode;
  static const String firebaseAuthEmulatorHost = String.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_HOST',
    defaultValue: firebaseEmulatorHost,
  );

  static const String _publicWebsiteUrl = String.fromEnvironment(
    'PUBLIC_WEBSITE_URL',
    defaultValue: 'https://ven-app-eefd2.web.app',
  );
  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _defaultAdminApiBaseUrl =
      'https://ven-app-4g3p.onrender.com';

  static String? validatedApiBaseUrl(
    String configuredUrl, {
    required bool releaseBuild,
    bool allowRenderHost = false,
  }) {
    final normalizedUrl = configuredUrl.trim();
    if (normalizedUrl.isEmpty) return null;

    final uri = Uri.tryParse(normalizedUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw StateError('API_BASE_URL must be an absolute HTTP(S) URL.');
    }
    if (releaseBuild && uri.scheme != 'https') {
      throw StateError('API_BASE_URL must use HTTPS outside debug builds.');
    }
    final host = uri.host.toLowerCase();
    if (releaseBuild && _isLocalOrPrivateHost(host)) {
      throw StateError(
        'API_BASE_URL must not use a local, emulator, or private-network host.',
      );
    }
    if (releaseBuild &&
        !allowRenderHost &&
        (host == 'onrender.com' || host.endsWith('.onrender.com'))) {
      return null;
    }
    return normalizedUrl.replaceFirst(RegExp(r'/+$'), '');
  }

  static String get adminApiBaseUrl {
    final baseUrl = validatedAdminApiBaseUrl(
      _apiBaseUrl.trim().isEmpty ? _defaultAdminApiBaseUrl : _apiBaseUrl,
      releaseBuild: !kDebugMode,
    );
    if (baseUrl == null) {
      throw StateError('The admin API URL is not configured.');
    }
    return baseUrl;
  }

  /// Admin authentication is Firebase-only. Render is reserved for FCM delivery.
  static String? get adminLoginApiBaseUrl => null;

  static String? validatedAdminApiBaseUrl(
    String configuredUrl, {
    required bool releaseBuild,
  }) {
    final baseUrl = validatedApiBaseUrl(
      configuredUrl,
      releaseBuild: releaseBuild,
      allowRenderHost: true,
    );
    if (releaseBuild &&
        baseUrl != null &&
        Uri.parse(baseUrl).host.toLowerCase() != 'ven-app-4g3p.onrender.com') {
      throw StateError(
        'The notification gateway must use the verified VEN APP Render service.',
      );
    }
    return baseUrl;
  }

  static bool _isLocalOrPrivateHost(String host) {
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host == '::1' ||
        host == '0:0:0:0:0:0:0:1' ||
        host == '10.0.2.2' ||
        host.contains(':')) {
      return true;
    }

    final octets = host.split('.');
    if (octets.length != 4 ||
        octets.any((octet) => !RegExp(r'^\d{1,3}$').hasMatch(octet))) {
      return false;
    }
    final address = octets.map(int.parse).toList(growable: false);
    if (address.any((octet) => octet > 255)) return true;
    final first = address[0];
    final second = address[1];
    return first == 0 ||
        first == 10 ||
        first == 127 ||
        (first == 169 && second == 254) ||
        (first == 172 && second >= 16 && second <= 31) ||
        (first == 192 && second == 168) ||
        (first == 100 && second >= 64 && second <= 127);
  }

  static Uri publicPageUri(String path) {
    final baseUri = Uri.tryParse(_publicWebsiteUrl);
    if (baseUri == null ||
        baseUri.scheme != 'https' ||
        !baseUri.hasAuthority ||
        baseUri.path.isNotEmpty ||
        baseUri.hasQuery ||
        baseUri.hasFragment ||
        !path.startsWith('/') ||
        path.startsWith('//')) {
      throw StateError(
        'PUBLIC_WEBSITE_URL must be an HTTPS origin and the page path '
        'must be absolute.',
      );
    }
    return baseUri.resolve(path);
  }

  /// The mobile application data plane is Firebase-only. This intentionally
  /// returns null so legacy API consumers cannot accidentally route app data
  /// through Render. The notification gateway uses [adminApiBaseUrl] directly.
  static String? get apiBaseUrlOrNull => null;

  static String get apiBaseUrl {
    final baseUrl = apiBaseUrlOrNull;
    if (baseUrl == null) {
      throw StateError(
        'The application data plane is Firebase-only. Render is reserved for the notification gateway.',
      );
    }
    return baseUrl;
  }

  static Uri apiUri(String path, {String? baseUrl}) {
    final base = Uri.parse(baseUrl ?? apiBaseUrl);
    final prefix = base.path.replaceFirst(RegExp(r'/+$'), '');
    final endpoint = path.replaceFirst(RegExp(r'^/+'), '');
    return base.replace(path: '$prefix/$endpoint', query: null, fragment: null);
  }
}
