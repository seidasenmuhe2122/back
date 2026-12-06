import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_config.dart';

class AppVersionInfo {
  const AppVersionInfo({
    required this.latestVersion,
    required this.minRequiredVersion,
    required this.appStoreUrl,
    required this.playStoreUrl,
    required this.isForceUpdate,
  });

  final String latestVersion;
  final String minRequiredVersion;
  final String appStoreUrl;
  final String playStoreUrl;
  final bool isForceUpdate;

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      latestVersion: json['latest_version'] ?? '1.0.0',
      minRequiredVersion: json['min_required_version'] ?? '1.0.0',
      appStoreUrl: json['app_store_url'] ?? 'https://apps.apple.com/',
      playStoreUrl: json['play_store_url'] ?? 'https://play.google.com/store',
      isForceUpdate: false,
    );
  }

  factory AppVersionInfo.fromFirebaseSettings(Map<String, dynamic> settings) {
    // The Admin Dashboard's canonical Firestore fields are
    // latestAppVersion/minimumAppVersion. Keep compatibility with documents
    // created by earlier migration builds that used latestVersion and
    // minimumRequiredVersion.
    final latestVersion = _requiredVersion(
      settings,
      settings.containsKey('latestAppVersion') ? 'latestAppVersion' : 'latestVersion',
    );
    final minRequiredVersion = _requiredVersion(
      settings,
      settings.containsKey('minimumAppVersion')
          ? 'minimumAppVersion'
          : 'minimumRequiredVersion',
    );
    return AppVersionInfo(
      latestVersion: latestVersion,
      minRequiredVersion: minRequiredVersion,
      appStoreUrl: _storeUrl(
        settings['appStoreUrl'],
        fallback: 'https://apps.apple.com/',
        field: 'appStoreUrl',
      ),
      playStoreUrl: _storeUrl(
        settings['playStoreUrl'],
        fallback: 'https://play.google.com/store',
        field: 'playStoreUrl',
      ),
      isForceUpdate: false,
    );
  }
}

String _requiredVersion(Map<String, dynamic> settings, String field) {
  final value = settings[field];
  if (value is! String || !RegExp(r'^\d+(?:\.\d+){0,2}$').hasMatch(value)) {
    throw FormatException('Firebase app setting "$field" is invalid.');
  }
  return value;
}

String _storeUrl(
  Object? value, {
  required String fallback,
  required String field,
}) {
  if (value == null || value == '') return fallback;
  if (value is! String) {
    throw FormatException('Firebase app setting "$field" is invalid.');
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    throw FormatException('Firebase app setting "$field" is invalid.');
  }
  return value;
}

class VersionUpdateService {
  static const Duration _requestTimeout = Duration(seconds: 15);

  static int _parseVersion(String? version) {
    final normalized = (version ?? '0.0.0').replaceAll(RegExp(r'[^0-9.]'), '');
    final parts = normalized
        .split('.')
        .where((value) => value.isNotEmpty)
        .toList();

    while (parts.length < 3) {
      parts.add('0');
    }

    final values = parts
        .take(3)
        .map((value) => int.tryParse(value) ?? 0)
        .toList();
    return (values[0] * 1000000) + (values[1] * 1000) + values[2];
  }

  static bool isUpdateRequired({
    required String currentVersion,
    required String minRequiredVersion,
  }) {
    return _parseVersion(currentVersion) < _parseVersion(minRequiredVersion);
  }

  static bool isNewVersionAvailable({
    required String currentVersion,
    required String latestVersion,
  }) {
    return _parseVersion(currentVersion) < _parseVersion(latestVersion);
  }

  static Future<AppVersionInfo> fetchVersionInfo({
    String? baseUrl,
    http.Client? client,
  }) async {
    if (AppConfig.firebaseBackendEnabled) {
      final settings = await FirebaseFirestore.instance
          .collection('appSettings')
          .doc('public')
          .get();
      final data = settings.data();
      if (data == null) {
        throw const FormatException(
          'Public Firebase app settings are unavailable.',
        );
      }
      return AppVersionInfo.fromFirebaseSettings(data);
    }

    if (baseUrl == null || baseUrl.trim().isEmpty) {
      throw ArgumentError.value(baseUrl, 'baseUrl', 'Must not be empty.');
    }
    final uri = AppConfig.apiUri('api/settings/1/', baseUrl: baseUrl);
    final request = client == null ? http.get(uri) : client.get(uri);
    final response = await request.timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw HttpException(
        'Version info request failed (HTTP ${response.statusCode}).',
        uri: uri,
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return AppVersionInfo.fromJson(data);
  }

  static Future<bool> shouldShowUpdateDialog({required String baseUrl}) async {
    try {
      final info = await fetchVersionInfo(baseUrl: baseUrl);
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      if (isUpdateRequired(
        currentVersion: currentVersion,
        minRequiredVersion: info.minRequiredVersion,
      )) {
        return true;
      }

      return isNewVersionAvailable(
        currentVersion: currentVersion,
        latestVersion: info.latestVersion,
      );
    } catch (_) {
      return false;
    }
  }
}
