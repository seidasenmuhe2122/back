import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:royal_pro_flutter/services/version_update_service.dart';

void main() {
  group('AppVersionInfo.fromFirebaseSettings', () {
    test('reads the migrated public app settings fields', () {
      final result = AppVersionInfo.fromFirebaseSettings({
        'latestVersion': '1.2.0',
        'minimumRequiredVersion': '1.0',
        'appStoreUrl': 'https://apps.apple.com/app/ven-app',
        'playStoreUrl':
            'https://play.google.com/store/apps/details?id=com.venapp.app',
      });

      expect(result.latestVersion, '1.2.0');
      expect(result.minRequiredVersion, '1.0');
      expect(result.appStoreUrl, 'https://apps.apple.com/app/ven-app');
      expect(
        result.playStoreUrl,
        'https://play.google.com/store/apps/details?id=com.venapp.app',
      );
    });

    test('reads the canonical fields written by the Admin Dashboard', () {
      final result = AppVersionInfo.fromFirebaseSettings({
        'latestAppVersion': '2.4.1',
        'minimumAppVersion': '2.1.0',
        'playStoreUrl': 'https://play.google.com/store/apps/details?id=com.venapp.app',
      });

      expect(result.latestVersion, '2.4.1');
      expect(result.minRequiredVersion, '2.1.0');
      expect(result.playStoreUrl, 'https://play.google.com/store/apps/details?id=com.venapp.app');
    });

    test('rejects invalid versions and non-HTTPS store links', () {
      expect(
        () => AppVersionInfo.fromFirebaseSettings({
          'latestVersion': 'latest',
          'minimumRequiredVersion': '1.0.0',
        }),
        throwsFormatException,
      );
      expect(
        () => AppVersionInfo.fromFirebaseSettings({
          'latestVersion': '1.2.0',
          'minimumRequiredVersion': '1.0.0',
          'playStoreUrl': 'http://example.test/store',
        }),
        throwsFormatException,
      );
    });
  });

  group('VersionUpdateService.fetchVersionInfo', () {
    test(
      'requests the settings endpoint and parses version information',
      () async {
        late Uri requestedUri;
        final client = MockClient((request) async {
          requestedUri = request.url;
          return http.Response(
            '{"latest_version":"1.2.0","min_required_version":"1.0.0",'
            '"app_store_url":"","play_store_url":"","is_force_update":true}',
            200,
          );
        });

        final result = await VersionUpdateService.fetchVersionInfo(
          baseUrl: 'https://api.example.test',
          client: client,
        );

        expect(
          requestedUri.toString(),
          'https://api.example.test/api/settings/1/',
        );
        expect(result.latestVersion, '1.2.0');
        expect(result.minRequiredVersion, '1.0.0');
        client.close();
      },
    );

    test(
      'reports non-success HTTP responses instead of fake version data',
      () async {
        final client = MockClient((_) async => http.Response('', 404));

        await expectLater(
          VersionUpdateService.fetchVersionInfo(
            baseUrl: 'https://api.example.test',
            client: client,
          ),
          throwsA(
            isA<HttpException>().having(
              (error) => error.message,
              'message',
              'Version info request failed (HTTP 404).',
            ),
          ),
        );
        client.close();
      },
    );

    test(
      'preserves host resolution errors for explicit caller handling',
      () async {
        final client = MockClient(
          (_) async => throw const SocketException('Failed host lookup'),
        );

        await expectLater(
          VersionUpdateService.fetchVersionInfo(
            baseUrl: 'https://api.example.test',
            client: client,
          ),
          throwsA(isA<SocketException>()),
        );
        client.close();
      },
    );
  });
}
