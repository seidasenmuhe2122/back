import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/config/ad_build_config.dart';

void main() {
  group('AdBuildConfig.isEnabledFor', () {
    test('allows debug builds to use the development ad configuration', () {
      expect(
        AdBuildConfig.isEnabledFor(
          debugBuild: true,
          adsEnabled: false,
          applicationId: '',
        ),
        isTrue,
      );
    });

    test('keeps release ads off unless explicitly configured', () {
      expect(
        AdBuildConfig.isEnabledFor(
          debugBuild: false,
          adsEnabled: false,
          applicationId: '',
        ),
        isFalse,
      );
      expect(
        AdBuildConfig.isEnabledFor(
          debugBuild: false,
          adsEnabled: true,
          applicationId: '',
        ),
        isFalse,
      );
    });

    test('rejects the sample application ID for release ads', () {
      expect(
        AdBuildConfig.isEnabledFor(
          debugBuild: false,
          adsEnabled: true,
          applicationId: 'ca-app-pub-3940256099942544~3347511713',
        ),
        isFalse,
      );
    });

    test('allows an explicitly configured production application ID', () {
      expect(
        AdBuildConfig.isEnabledFor(
          debugBuild: false,
          adsEnabled: true,
          applicationId: 'ca-app-pub-1234567890123456~1234567890',
        ),
        isTrue,
      );
    });
  });
}
