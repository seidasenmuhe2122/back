import 'package:flutter/foundation.dart';

class AdBuildConfig {
  AdBuildConfig._();

  static const bool _adsEnabled = bool.fromEnvironment(
    'VEN_APP_ADS_ENABLED',
    defaultValue: false,
  );
  static const String _admobAppId = String.fromEnvironment('ADMOB_APP_ID');

  static String get applicationId => _admobAppId;

  static bool get enabled => isEnabledFor(
    debugBuild: kDebugMode,
    adsEnabled: _adsEnabled,
    applicationId: _admobAppId,
  );

  static bool isEnabledFor({
    required bool debugBuild,
    required bool adsEnabled,
    required String applicationId,
  }) {
    if (debugBuild) return true;
    return adsEnabled &&
        RegExp(r'^ca-app-pub-\d{16}~\d{10}$').hasMatch(applicationId) &&
        applicationId != 'ca-app-pub-3940256099942544~3347511713';
  }
}
