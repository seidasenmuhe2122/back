# Flutter SDK Environment Recovery Report

**Date:** 2026-11-01  
**Project:** `flutter_integration`  
**Result:** Flutter SDK access recovered. Project dependency resolution succeeds; analysis and tests are blocked by a project compile error noted below.

## Existing SDK and PATH

- The active SDK was `C:\flutter`, on the stable channel: Flutter 3.19.0, Dart 3.3.0 (framework revision `bae5e49bc2`, dated 2024-02-13).
- Before recovery, `C:\flutter\bin` was the final entry in the process PATH and was present in the user PATH. The SDK's Git checkout was clean and on `stable`.
- No other Flutter SDK was found in the common SDK, user, download, project, or named SDK locations inspected. The scan was not an exhaustive search of every drive.
- The project requires Dart `>=3.13.0 <4.0.0` in `pubspec.yaml`; its resolved dependencies also require Flutter >=3.47.0.

## Official target and source verification

The official Flutter Windows release metadata at [releases_windows.json](https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json) identified **Flutter 3.47.9 stable**, bundled with **Dart 3.13.7**, as the newest stable release available at the time of recovery. The minimum stable release, Flutter 3.47.0, bundles Dart 3.13.0.

- Official archive: [flutter_windows_3.47.9-stable.zip](https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_3.47.9-stable.zip)
- Official archive SHA-256 from release metadata: `d8e2b5977e09082c6440f89dc1aa887b94c8fbcc3b39222797046295a3f68a9e`
- Downloaded size: 1,939,451,626 bytes
- Computed SHA-256: `d8e2b5977e09082c6440f89dc1aa887b94c8fbcc3b39222797046295a3f68a9e` — match

## Download issue and recovery

The official release metadata and archive endpoint were reachable. The initial archive download was interrupted by `curl: (56) Recv failure: Connection was reset`; this was a transfer interruption, not an inaccessible or untrusted source. The official Google Cloud Storage endpoint advertised byte-range support (`Accept-Ranges: bytes`, HTTP 206), so the transfer resumed from the partial file using the same official URL. The complete archive passed the official SHA-256 check before extraction. No mirror or third-party SDK source was used.

## Installation and PATH

- Extracted the verified SDK side-by-side at `C:\flutter-sdk-recovery-20261101\flutter`.
- Kept the original `C:\flutter` installation intact.
- After verifying the extracted SDK, updated the persistent **user PATH** to put `C:\flutter-sdk-recovery-20261101\flutter\bin` first and remove the old `C:\flutter\bin` entry. The machine PATH was not changed.
- The active command resolution now selects `C:\flutter-sdk-recovery-20261101\flutter\bin\flutter.bat` and `dart.bat`.

## Verification results

| Command | Result |
|---|---|
| `flutter --version` | Passed: Flutter 3.47.9 stable, Dart 3.13.7. |
| `dart --version` | Passed: Dart 3.13.7 stable, Windows x64. |
| `flutter doctor -v` | Exit code 0. Flutter, Windows, Chrome, Edge, connected-device detection, and network checks passed. Doctor reported Android SDK and Visual Studio issues below. |
| `flutter pub get` | Exit code 0. Dependencies resolved; Pub reported 13 dependency additions/changes and noted 37 packages have newer versions outside current constraints. No dependency downgrade was requested or performed. |
| `flutter analyze` | Exit code 1: 22 issues reported. Two errors at `lib/services/notification_service.dart:28` say `FlutterLocalNotificationsPlugin()` is non-const but is used in a const expression; the remaining diagnostics are warnings/info, including deprecated APIs. No application source was changed to address them. |
| `flutter test` | Exit code 1: 23 tests passed, but `test/auth_screen_test.dart` could not compile because of the same non-const `FlutterLocalNotificationsPlugin()` error in `lib/services/notification_service.dart:28`. |

`flutter pub get` updated `flutter_integration/pubspec.lock` to resolve the current `pubspec.yaml`; it did not alter the manifest's SDK constraint. No Flutter application source, Firebase configuration, backend, identifiers, or signing configuration was changed as part of this recovery.

## Remaining platform and project blockers

- **Android:** `flutter doctor -v` detects Android SDK 33.0.2 but reports that Flutter requires Android SDK 36 and Android Build Tools 28.0.3. The inspected SDK currently contains platform `android-33` and build-tools `33.0.2`; the project Gradle configuration sets compile/target SDK 36. Install the required Android SDK components before Android builds. Java 27.0.1.0.3 is active; the project config targets Java/Kotlin 17. Gradle/JDK build compatibility has not been validated.
- **iOS/macOS:** This is a Windows host. Xcode, `xcodebuild`, and CocoaPods are unavailable, so iOS builds, signing, and simulator/device verification require macOS with Xcode and the appropriate Apple signing setup.
- **Windows desktop:** `flutter doctor -v` reports Visual Studio is not installed. Install Visual Studio with the Desktop development with C++ workload only if Windows desktop builds are needed.
- **Flutter analysis/tests:** The SDK blocker is resolved, but analysis and the full test suite cannot pass until the existing notification-service compile error is fixed. That application change is outside this environment-only recovery.
