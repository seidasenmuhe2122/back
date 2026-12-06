# VEN APP Next Phase Readiness

**Assessment date:** 2026-11-01  
**Scope:** Local Firebase Auth Emulator and Android debug build only. This is not authorization for a production rollout.

## Ready

- `firebase.json` preserves the existing Firestore and Storage rule references and now configures only a loopback Auth Emulator (`127.0.0.1:9099`) and loopback Emulator UI (`127.0.0.1:4000`).
- CLI invocation can specify `--project ven-app-eefd2` without a `.firebaserc`; that ID is for the local emulator command only.
- Flutter's pilot remains opt-in, release-disabled, local-emulator-only, and local-Django-link-only.
- Firebase CLI 15.34.2 is installed; the Auth Emulator started only on `127.0.0.1:9099` and passed a local HTTP health/config check. It was stopped after tests.
- Auth Emulator REST flows and a real emulator-issued token through the Django Admin SDK/link endpoint passed using an isolated temporary SQLite database. No service-account credentials were used. Remote emulator hosts/wrong project IDs are rejected by the local Django verifier configuration.
- Full Flutter (42) and Django (126) suites passed; targeted Flutter analysis, Django checks, migration consistency, and `git diff --check` passed.
- No live Firebase, billing, deployment, production data, or secret was accessed.

## Remaining emulator/device limits

1. No Android Emulator or physical Android device is installed/attached. Flutter's native Firebase Auth SDK connection, app-based session restoration/sign-out, and on-device UX remain unverified. Emulator REST tests are real Auth Emulator tests, not Flutter SDK tests or mocks.
2. The Firebase CLI emitted an npm engine warning because Node 26.13.0 is newer than `superstatic@10.0.0`'s declared 20/22/24 support; CLI 15.34.2 and Auth Emulator nevertheless ran successfully.
3. OOB verification/reset actions were processed through the emulator API; no actual email delivery was attempted.

## Blocked before Android build

- The previous Gradle wrapper attempt failed after a connection reset and DNS error for `services.gradle.org`. A subsequent retry resolved DNS and connected to HTTPS, but downloaded only about 107 MB in roughly 12 minutes. It was stopped manually before completion; no APK was produced and the interrupted command has no exit code. The exact current blocker is an impractically slow official distribution transfer, not a TLS workaround or an alternate download.
- JDK 27 is outside Gradle 9.3.1's supported runtime (JVM 17–25).
- Only Android API 33 / Build Tools 33.0.2 are recognized as installed. API 36 is absent, and the `build-tools\36.0.0` directory contains only an `.installer` marker; the app is configured for compile/target API 36 and AGP 9.1.0 requires Build Tools 36.0.0.
- The latest `flutter doctor -v` exits 0 but reports the Android toolchain as incomplete and a semaphore timeout while checking `https://maven.google.com/`. This is an additional dependency-network blocker; no certificate checks were bypassed.
- AGP 9.1.0 and Gradle 9.3.1 are a compatible configured pair. Do not upgrade or downgrade them to work around machine setup.

## User confirmation needed

Before any installation or system configuration, ask the owner to approve:

- A supported JDK (17 preferred by AGP 9.1; Java 25 is within Gradle 9.3.1's documented range).
- Android SDK Platform 36 and Build Tools 36.0.0; optionally Android Emulator plus a test system image.

Official installation references:

- Firebase CLI (Windows options): <https://firebase.google.com/docs/cli>
- Emulator prerequisites/configuration: <https://firebase.google.com/docs/emulator-suite/install_and_configure>
- AGP 9.1 compatibility: <https://developer.android.com/build/releases/agp-9-1-0-release-notes>
- Gradle 9.3.1 JVM compatibility: <https://docs.gradle.org/9.3.1/userguide/compatibility.html>
- Android SDK Manager: <https://developer.android.com/studio/intro/update#sdk-manager>

## Exact next commands after approved installation

The earlier official standalone install attempt was:

```powershell
New-Item -ItemType Directory -Force -Path "$env:LOCALAPPDATA\Firebase"
Invoke-WebRequest `
  -Uri 'https://firebase.tools/bin/win/instant/latest' `
  -OutFile "$env:LOCALAPPDATA\Firebase\firebase.exe"
& "$env:LOCALAPPDATA\Firebase\firebase.exe" --version
```

The downloaded executable failed `--version` and was removed. The CLI was later installed per-user after approval with `npm.cmd install --global firebase-tools` (exit 0; version 15.34.2). Do not run `firebase login` for local emulator testing.

Start the Auth Emulator only:

```powershell
Set-Location C:\ven-app
firebase.cmd emulators:start --only auth --project ven-app-eefd2
```

The emulator was started and tested in this task, then stopped. Use `firebase.cmd` to avoid the PowerShell script execution-policy shim.

Install the missing Android SDK packages with explicit SDK root after approval:

```powershell
$sdk = 'C:\Users\XIO\AppData\Local\Android\Sdk'
& "$sdk\cmdline-tools\latest\bin\sdkmanager.bat" `
  "--sdk_root=$sdk" `
  'platforms;android-36' `
  'build-tools;36.0.0'
```

One official JDK option is `winget install --id Microsoft.OpenJDK.17 --exact`; setting `JAVA_HOME` to the installed JDK is required before Gradle.

Run local Django with the fixed emulator project ID and local host. The server verifier needs no service-account credentials in this mode:

```powershell
Set-Location C:\ven-app
$env:DATABASE_URL = 'sqlite:///C:/Users/XIO/AppData/Local/Temp/ven-auth-emulator-test.sqlite3'
$env:FIREBASE_PROJECT_ID = 'ven-app-eefd2'
$env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099'
.\.venv\Scripts\python.exe manage.py migrate
.\.venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000
```

The temporary database URL is intentional: without it, `myapp.settings` uses the repository's `db.sqlite3`. The local Auth verifier uses a named Firebase Admin app without service-account credentials only when the host and project ID match the strict local allowlist. It rejects remote hosts and other project IDs; unset the emulator host outside this local test.

Build Android debug once Gradle network access, supported JDK, and API 36 SDK packages are available:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter build apk --debug
```

Emulator app run:

```powershell
flutter run `
  --dart-define=FIREBASE_AUTH_PILOT_ENABLED=true `
  --dart-define=FIREBASE_AUTH_EMULATOR_HOST=10.0.2.2 `
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9099 `
  --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

The emulator command, REST/Django integration, Flutter app build, and on-device client test are separate checks. REST/Django emulator success does not prove Flutter SDK/device behavior, and a successful APK build alone does not prove authentication.

## Worktree protection

The worktree was already dirty at task start, including Firebase pilot/account changes, generated Flutter files, and untracked setup/report files. Those changes were preserved. This task did not reset or commit the worktree, access the repository `db.sqlite3` for integration, or alter production authentication/data. The emulator-only Django verifier and its focused tests are the implementation changes made during this verification.

## Explicitly out of scope

Do not begin Firestore data migration, Storage activation, FCM architecture migration, Cloud Run/deployment, production cutover, user migration, or Django authentication removal.
