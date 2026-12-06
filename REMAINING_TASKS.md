# VEN APP — Remaining Tasks

## Continuation update — 2026-12-03

1. Finish and checksum-verify the official Flutter 3.50.1 byte-range download,
   extract only into a new SDK directory, then run `flutter --version`,
   `dart --version`, `flutter pub get`, `flutter analyze`, and full
   `flutter test`.
2. Locate or install an Android SDK and ADB in a separate path. Confirm the
   local Java/Gradle compatibility before attempting an Android build.
3. Confirm the existing upload keystore found in the independent worktree is
   the authorized Play upload key and matches the Play Console certificate.
   Do not copy, alter, or disclose its secret configuration without that
   confirmation.
4. Investigate compatible package-maintainer updates for the 10 npm findings.
   Current locked toolchain ranges have no `npm audit fix` remediation; do not
   use force upgrades or overrides without compatibility testing.
5. After toolchains are available, build and verify signed APK/AAB, run device
   smoke tests if a device is attached, and prepare a clean ZIP only after all
   required checks pass.
6. Live Firebase/Render/Play checks still require authorized read-only access;
   no live actions were taken.

## 2026-12-03 owner/action blockers

1. Provide or install a valid Flutter 3.13+ SDK at an alternate location.
   The existing `C:\flutter` SDK remains on Dart 3.3.0 and has not been
   overwritten. The prepared archive attempts were invalid or incomplete.
2. Configure the existing release signing owner-provided keystore and
   `android/key.properties`. Never create or replace production signing
   credentials without the owner's authorization.
3. Connect an authorized Android device and rerun the ADB installation and
   smoke-test checklist.
4. Obtain explicit owner authorization and credentials before live Firebase,
   Render, Play Console, or production deployment actions.
5. Decide whether to retain or safely upgrade the development-only emulator
   toolchain. The 10 npm findings currently require breaking changes or forced
   upgrades for some packages; do not use `--force` until compatibility testing.

No live-service deployment, role mutation, credential rotation, or production
data operation was performed.

## Requires owner/administrator action

1. Install Flutter stable compatible with Dart >=3.13 in a networked environment and rerun analyze/tests/coverage/build.
2. Decide whether legacy Django `/api/v1/admin/*` and public legal routes are intentionally deprecated or must be restored. Stale tests must not be altered merely to force PASS.
3. Authenticate Firebase CLI only under owner authorization and verify live project configuration and deployed rules.
4. Confirm Render `FIREBASE_PROJECT_ID` and `FIREBASE_SERVICE_ACCOUNT_JSON` for `ven-app-eefd2`.
5. Rehearse legacy migration with a verified backup and non-production Firebase project.
6. Provide the owner's existing Android signing setup locally; never create or replace the release key.
7. Complete physical-device testing and Play Console certificate, store, privacy, and target-audience checks.
8. Run iOS release validation on macOS with owner signing.

## Safe follow-up

- Resolve or document emulator dev-tool audit findings after selecting compatible upgraded packages.
- Reconcile the Django test suite with the final notification-gateway architecture.
- Rebuild signed Android release artifacts only after owner approval.
- Rerun the complete Django suite after the environment permits shell execution.
- Extract and verify the downloaded separate Flutter 3.50.1 SDK, then run Flutter doctor, pub get, analyze, and tests.

## 2026-12-04 continuation backlog

1. Stabilize the separate Flutter SDK cache/extraction and confirm `flutter pub get` exits 0, then run `flutter analyze`, `flutter test`, and integration tests.
2. Install or locate Java 17 and Android SDK platform/build-tools 36 in `C:\VEN_SDK\android` or an equivalent separate location.
3. Owner action: provide the existing release keystore and `android/key.properties` locally. Do not generate or replace credentials.
4. Resolve npm development advisories only with tested compatible upgrades. The remaining 10 are unresolved and `--force` was not used.
5. Run ADB/device smoke tests only if an owner-authorized Android device is connected.
6. Build signed APK/AAB only after Flutter checks, Android SDK setup, and owner signing configuration are available.
7. Obtain owner authorization for live Firebase/Render/Play Console read-only or deployment actions.
