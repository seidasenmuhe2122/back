# VEN APP Android Build Verification Report

**Date:** 2026-11-01  
**Application ID:** `com.venapp.app`  
**Scope:** Local debug APK build investigation. No release build or deployment.

## Environment

| Component | Observed |
|---|---|
| Flutter | 3.47.9 stable, revision `c197ca5199` |
| Dart | 3.13.7 |
| Java | 27.0.1 (`C:\Program Files\Java\jdk-27.0.1.0.3`) |
| Android SDK | `C:\Users\XIO\AppData\Local\Android\Sdk` |
| Android SDK Platform(s) | API 33 only |
| Build Tools | SDK Manager recognizes 33.0.2 only. A `build-tools\36.0.0` directory exists but contains only an `.installer` marker and is not recognized as an installed package. |
| Platform Tools / ADB | 37.0.1; installed and working |
| Android Emulator | Not installed; `adb devices -l` showed no devices. Flutter Doctor lists only Windows, Chrome, and Edge as available devices. |
| Android Gradle Plugin | 9.1.0 |
| Gradle wrapper | 9.3.1 |
| Android compile SDK | 36 |
| Android target SDK | 36 |
| Configured NDK | Flutter's `flutter.ndkVersion`; SDK inspection found no NDK package. |

## Compatibility analysis

The project has AGP 9.1.0 with Gradle 9.3.1. Official AGP 9.1 release notes specify Gradle 9.3.1, JDK 17, and Android SDK Build Tools 36.0.0. Thus the checked-in AGP/Gradle versions agree; no Gradle, AGP, Kotlin, Flutter, or dependency version was changed.

The configured JDK is Java 27. Gradle 9.3.1's official compatibility matrix supports running Gradle on JVM 17 through 25 and explicitly does not yet support JVM 26+. Java 27 is therefore outside Gradle's supported runtime range. The Android SDK is also missing the configured compile SDK (API 36) and required Build Tools 36.0.0. A working Android build requires a supported JDK (JDK 17 is AGP's documented default; JDK 25 is within Gradle 9.3.1's supported range) and the missing SDK components.

The SDK Manager found under the inherited PATH resolves to `C:\cmdline-tools\latest\bin\sdkmanager.bat`, which misidentifies the SDK root as `C:\`. The manager installed under the configured Android SDK was invoked with an explicit `--sdk_root`; it correctly reported only API 33 and Build Tools 33.0.2. A separate `build-tools\36.0.0` directory contains only an `.installer` marker, so it is an incomplete/unrecognized package rather than an installed 36.0.0 build-tools version. `flutter doctor -v` (exit 0 with warnings) reports the Android SDK 33.0.2 toolchain as incomplete, requires API 36, and reports a semaphore timeout checking `https://maven.google.com/`. Android licenses are accepted. No PATH or SDK configuration was changed.

Official references:

- <https://developer.android.com/build/releases/agp-9-1-0-release-notes>
- <https://docs.gradle.org/9.3.1/userguide/compatibility.html>
- <https://developer.android.com/studio/intro/update#sdk-manager>

## Build attempt

Command:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter build apk --debug
```

Result: **FAILED; no APK produced.** The initial build attempt tried to fetch `https://services.gradle.org/distributions/gradle-9.3.1-all.zip`, then failed with `java.net.SocketException: Connection reset` and retry `java.net.UnknownHostException: services.gradle.org`. A second attempt remained at `Running Gradle task 'assembleDebug'...` without further output for over six minutes and was stopped. Neither attempt reached project configuration or compilation. No TLS validation was bypassed, no alternate distribution was downloaded, and no build versions were changed.

Because the build stopped before Gradle execution, Java 27 compatibility and missing API 36/Build Tools 36.0.0 are additional verified blockers, not failures observed during compilation.

### Current retry

A further `flutter build apk --debug` attempt reached `Running Gradle task 'assembleDebug'...` and began downloading the official Gradle wrapper. DNS resolution and TCP connectivity to `services.gradle.org:443` succeeded, but the transfer was too slow to finish: after roughly 12 minutes the `.part` file contained about 107 MB. The retry was manually stopped; it therefore has no process exit code and produced no APK. The partial wrapper download remains in the user Gradle cache. TLS verification remained enabled, and no alternate distribution was used. This confirms that network access is not wholly blocked, but the wrapper download is not currently completing at a practical rate. The Java and Android SDK compatibility blockers remain regardless of the download.

## Dependency and test status

- `flutter pub get`: PASS, exit 0; `firebase_auth` and existing Flutter dependencies resolved.
- `flutter test`: PASS, all 42 tests.
- Targeted `flutter analyze` for modified pilot files: PASS, no issues.
- `flutter doctor -v`: exit 0 with Android toolchain/network warnings; reports API 36 required and a semaphore timeout checking `maven.google.com`.
- Android APK build: NOT PRODUCED. An earlier attempt exited 1 on reset/DNS errors; the latest retry was manually stopped during a slow official Gradle distribution download (no exit code). It also requires a supported JDK/API 36/Build Tools 36.0.0.
- Android device/emulator test: NOT RUN; Android Emulator component/device absent.
- Firebase Auth Emulator REST and actual Django Admin token integration: PASS; separate from Android build/client-device verification.
- Flutter's native Firebase Auth client on an Android emulator/device: NOT RUN.
- Live Firebase: NOT PERFORMED.

## Official local remedy

After confirmation to install required tooling, use a supported JDK and the Android SDK Manager rooted at `C:\Users\XIO\AppData\Local\Android\Sdk` to install:

```text
platforms;android-36
build-tools;36.0.0
```

Using the already installed SDK Manager, the exact package command is:

```powershell
$sdk = 'C:\Users\XIO\AppData\Local\Android\Sdk'
& "$sdk\cmdline-tools\latest\bin\sdkmanager.bat" `
  "--sdk_root=$sdk" `
  'platforms;android-36' `
  'build-tools;36.0.0'
```

Installing an approved Microsoft OpenJDK 17 build through the official Windows package manager is one option:

```powershell
winget install --id Microsoft.OpenJDK.17 --exact
```

If an Android virtual device is needed, install the Android Emulator and an appropriate system image through Android Studio's SDK/Device Manager. Then set `JAVA_HOME` to the approved JDK for the build and allow the Gradle wrapper to download from the official `services.gradle.org` endpoint only when network access is available. Do not change project Gradle/AGP versions to mask an environment blocker.

## 2026-11-01 repair-session update

The current repair session independently reran checks and attempted local environment repairs:

- Flutter 3.47.9 / Dart 3.13.7; Node 26.13.0; Firebase CLI 15.34.2; Python 3.13.16 in `.venv`.
- `flutter pub get`: PASS, exit 0.
- Targeted Auth-pilot `flutter analyze`: PASS, exit 0, no issues.
- Full `flutter analyze`: exit 1 with 19 info-level diagnostics in six files (`main.dart`, `article_detail_screen.dart`, `feedback_screen.dart`, `settings_screen.dart`, `article_service.dart`, and `notification_service.dart`).
- `flutter test`: PASS, 42 tests.
- Django `manage.py test`: PASS, 126 tests, 259.707 seconds.
- `manage.py check` and `makemigrations --check --dry-run`: both PASS, exit 0.
- Firebase Auth pilot tests: PASS, 15 mocked Flutter tests; Django `FirebaseIdentityLinkTests`: PASS, 16 tests.
- Auth Emulator REST tests passed sign-up, sign-in, duplicate/invalid credential rejection, verification, and password reset. A separate real emulator token linked through Django using an isolated temporary SQLite database; anonymous access was rejected and account ID, role, staff flag, and permissions were preserved. Emulator was stopped and its ports verified closed.
- The official SDK Manager installed Build Tools 36.0.0. Android API 36 package installation was started, but completion was not verified; the last installed-package inventory showed API 33 only. Final Flutter Doctor confirms `platforms\android-36\android.jar` is missing.
- Current `JAVA_HOME` remains machine-wide `C:\Program Files\Java\jdk-27.0.1.0.3`; user `JAVA_HOME` is unset. No environment variables or PATH were changed.
- Microsoft OpenJDK 17.0.21.1021 was identified from the official WinGet source. Its per-user WinGet installation returned “No applicable installer found”; resumable direct official archive download experienced stalled/reset connections and was not checksum-verified or installed.
- After owner approval, the official machine-scope WinGet installation was also attempted. It remained at “Downloading” for several minutes before the MSI/elevation step and was stopped; JDK 17 was not installed.
- The incomplete official JDK archive remains at `%LOCALAPPDATA%\Temp\ven-app-microsoft-jdk-17.0.21.0.2.zip` (41,119,591 bytes at the last check); it must not be used until its full published SHA-256 is verified.
- The local wrapper cache did not contain a complete Gradle 9.3.1 distribution. No APK was produced during this repair session.
- Final `flutter doctor -v` exited 0 with two warning categories: incomplete Android SDK API 36 (`android.jar` missing) and absent Visual Studio (not needed for Android). Network-resource checks passed.
- `git diff --check`: exit 0; Git emitted LF-to-CRLF working-copy warnings. Worktree had pre-existing dirty/untracked project files; none were reverted.

See [VEN_APP_ANDROID_DEBUG_BUILD_REPORT.md](./VEN_APP_ANDROID_DEBUG_BUILD_REPORT.md) for the exact build configuration and retry prerequisites. This update does not claim API 36, a supported JDK, Gradle distribution, APK, or release build is ready.

## 2026-12-04 active-workspace verification

| Check | Current result |
|---|---|
| Android SDK / `ANDROID_HOME` / `ANDROID_SDK_ROOT` | BLOCKED — no SDK root configured or found in the active user's standard locations |
| SDK Manager / ADB | BLOCKED — `C:\cmdline-tools` has no `sdkmanager.bat`; `adb.exe` is absent and `where adb` found nothing |
| Java / Gradle | FAIL — Java 27.0.1 is active; wrapper is Gradle 9.3.1, AGP 9.1.0, Kotlin plugin 2.4.0; Gradle 9.3.1 distribution is not cached |
| Active release signing config | BLOCKED — `C:\VEN_APP\android\key.properties` and a keystore are absent |
| External keystore candidate | PARTIAL — keytool read the configured alias as a private-key entry and its certificate is currently valid; it is in a separate `C:\VEN-APP` worktree, its filesystem owner cannot be confirmed as the current owner, and Play Console certificate matching is unverified. It was not copied or used. |
| Signed APK / AAB | NOT RUN — Android toolchain and active owner-authorized signing configuration are unresolved |
| Device smoke test | NOT RUN — ADB is unavailable, so no connected device could be detected |

No signing credential, SDK, production configuration, or existing release
artifact was changed. Do not use the external key candidate unless its owner
and Play upload-certificate association are confirmed and the owner explicitly
authorizes it for this active source tree.
