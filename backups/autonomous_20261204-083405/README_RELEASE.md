# VEN APP — Release workspace

This workspace combines the latest supplied Flutter client (`ven2.zip`), Django application (`ven3.zip`), Django project configuration (`myapp.zip`), and deployment/release configuration (`ven4.zip`). The original uploaded archives are not modified.

## Project identity

- Android application ID: `com.venapp.app`
- Firebase project: `ven-app-eefd2`
- Flutter package version: see `pubspec.yaml`
- Android minimum SDK: 24 (Android 7.0)
- Android target SDK: 36

## Local setup

1. Install the Flutter SDK version compatible with `pubspec.yaml`, Android SDK 36, and Java 17.
2. Run `flutter pub get` from this directory.
3. Configure Django environment variables using `.env.example`; never use development secrets in production.
4. Configure the existing Play upload keystore locally at `android/key.properties`. The private keystore and passwords are intentionally not included in this ZIP.
5. Run `.uild_release.ps1` in PowerShell to run Flutter analysis/tests and create signed AAB/APK artifacts.

## AdMob

- Ad Unit IDs (banner/native/interstitial/rewarded) can be maintained in the authenticated Super Admin settings panel and the Django admin.
- The Android AdMob App ID is a native manifest value. It must be supplied at build time; it cannot be activated by changing a remote setting after installation.
- To build with production AdMob integration, set `VEN_APP_ADS_ENABLED=true` and `ADMOB_APP_ID=ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY` in the build environment before running the release script.
- Keep ads disabled until the AdMob app is approved/configured and consent/privacy requirements are satisfied. Never ship Google sample ad-unit IDs as production placements.

## Important

This ZIP is a source workspace, not a claim of a verified Play Store release. Flutter/Django runtime tests and signed release builds must pass on a machine with the required SDKs, private signing key, and deployment environment. The audit report documents what was and was not verified in this environment.
