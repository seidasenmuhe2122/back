# Flutter SDK Compatibility Report

**Status:** Blocked; the compatible SDK could not be installed in this environment.  
**Project:** `flutter_integration` — VEN APP, `com.venapp.app`  
**Verification date:** 2026-11-01

## Required SDK and active executable

The resolved dependency lockfile declares a minimum Flutter version of
`3.47.0` and Dart `>=3.13.0 <4.0.0`. The app's `pubspec.yaml` independently
requires Dart `>=3.13.0 <4.0.0`. Therefore, the minimum allowed by the
current resolved dependencies is **Flutter 3.47.0 or later with Dart 3.13.0
or later**. No packages were upgraded to work around this requirement.

The active commands resolve to `C:\flutter\bin\flutter.bat` and
`C:\flutter\bin\dart.bat`; both report:

- Flutter 3.19.0, stable channel, framework revision `bae5e49bc2`
- Dart 3.3.0

These are not compatible with the project's declared SDK constraints.
Official Flutter release metadata/archive access failed with a network/TLS
error, so no newer SDK was downloaded or installed and no SDK upgrade is
claimed. The existing project and active SDK were left in place.

## Platform toolchain inspection

| Component | Observed state | Compatibility impact |
|---|---|---|
| Android SDK | `C:\Users\XIO\AppData\Local\Android\Sdk`; only Android platform 33 and build-tools 33.0.2 are installed; licenses accepted. | App Gradle config sets compile/target SDK 36. Install platform/build tools 36 before validating an Android build. |
| Java | Java 27.0.1.0.3 is active. Android source/target and Kotlin bytecode targets are Java 17. | Source compatibility is set to 17, but this does not prove that the configured Gradle/Android plugin combination supports the active Java 27 runtime. Validate with the selected Flutter/Gradle toolchain; use a supported JDK if required. |
| Android build | Gradle wrapper 9.3.1, Android Gradle Plugin 9.1.0, Kotlin plugin 2.4.0. | No Gradle build was possible while Flutter dependency resolution fails. |
| Android Studio | Not installed. | `flutter doctor` warns; command-line Android tools are present. |
| Android device/emulator | None connected. `flutter doctor` found Windows, Chrome, and Edge. | No Android installation, Firebase, or device testing was performed. |
| iOS | Deployment target is iOS 15.0. This host is Windows; `xcodebuild`/Xcode is unavailable. | iOS build, CocoaPods integration, signing, and IPA generation require macOS/Xcode and Apple signing configuration. |

`flutter doctor -v` exited successfully but reported issues: Android Studio is
absent, Visual Studio is absent (relevant only to Windows desktop builds), and
the Maven network check timed out. Android toolchain detection itself passed,
but the installed Android platform is below the project's configured SDK 36.

## Commands run

| Command | Result |
|---|---|
| `flutter --version` | Ran successfully; reports Flutter 3.19.0 / Dart 3.3.0, which fails the project constraints. |
| `dart --version` | Ran successfully; reports Dart 3.3.0, below the required 3.13.0. |
| `flutter doctor -v` | Ran; reports the platform and network findings above. |
| `flutter pub get` | Failed before resolving packages: Dart 3.3.0 does not satisfy `>=3.13.0 <4.0.0`. |
| `flutter analyze` | Failed before analysis for the same Dart SDK constraint. |
| `flutter test` | Failed before executing tests for the same Dart SDK constraint. |

No Flutter analyzer/test results are available; the tests were not executed.
`flutter clean` was not run because the required compatible SDK is not active
and cleaning cannot resolve the SDK mismatch.

## Remaining steps

1. Provide network access to the official Flutter SDK archive or install an
   owner-provided official stable SDK at version 3.47.0 or later with Dart
   3.13.0 or later. Do not use an unverified mirror.
2. Verify `Get-Command flutter,dart`, `flutter --version`, `dart --version`,
   and `flutter doctor -v` resolve to the intended SDK.
3. Install Android SDK platform/build tools 36 and validate the Gradle runtime
   JDK against Gradle 9.3.1 and AGP 9.1.0.
4. Run `flutter clean`, `flutter pub get`, `flutter analyze`, and
   `flutter test`; resolve actual failures without broad dependency upgrades.
5. For iOS verification, use a macOS host with Xcode, CocoaPods, the
   `com.venapp.app` Apple app registration, signing certificate, and
   provisioning profile.

Firebase Auth client implementation remains gated on step 4 succeeding.
