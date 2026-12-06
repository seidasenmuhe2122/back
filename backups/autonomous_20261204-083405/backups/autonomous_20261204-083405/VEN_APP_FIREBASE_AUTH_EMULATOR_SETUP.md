# VEN APP Firebase Auth Emulator Setup

This is a local-only setup guide. Firebase CLI 15.34.2 was installed per-user with approval and the Auth Emulator was run successfully. Do not substitute live Firebase Authentication or run `firebase login`.

## Local Authentication Emulator

1. From `C:\ven-app`, start only the Authentication Emulator, using the existing project ID:

   ```powershell
   firebase.cmd emulators:start --only auth --project ven-app-eefd2
   ```

   This starts Auth on `127.0.0.1:9099` and the configured Emulator UI on `127.0.0.1:4000`. It does not start Firestore or Storage and does not deploy rules, functions, indexes, or other resources. Do not run `firebase deploy`.
2. Configure a separate PowerShell terminal to run Django locally against an isolated test database:

   ```powershell
   Set-Location C:\ven-app
   $env:DATABASE_URL = 'sqlite:///C:/Users/XIO/AppData/Local/Temp/ven-auth-emulator-test.sqlite3'
   $env:FIREBASE_PROJECT_ID = 'ven-app-eefd2'
   $env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099'
   .\.venv\Scripts\python.exe manage.py migrate
   .\.venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000
   ```

   The local Django verifier initializes a credential-free Admin app only for the exact emulator host `127.0.0.1:9099` and project `ven-app-eefd2`. It fails closed for remote hosts or other project IDs. No service-account credential is needed for this emulator-only path. Without `DATABASE_URL`, Django defaults to the repository's `db.sqlite3`; do not use that database for this test.
3. Run the Flutter pilot against the local emulator and local Django server. From `C:\ven-app\flutter_integration`:

   **Android emulator**

   ```powershell
   flutter run `
     --dart-define=FIREBASE_AUTH_PILOT_ENABLED=true `
     --dart-define=FIREBASE_AUTH_EMULATOR_HOST=10.0.2.2 `
     --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9099 `
     --dart-define=API_BASE_URL=http://10.0.2.2:8000
   ```

   **iOS simulator**

   ```powershell
   flutter run `
     --dart-define=FIREBASE_AUTH_PILOT_ENABLED=true `
     --dart-define=FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1 `
     --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9099 `
     --dart-define=API_BASE_URL=http://127.0.0.1:8000
   ```

   Use a local test Django account first. The client rejects non-loopback Firebase emulator hosts and non-local Django API hosts. In particular, `ven-app.onrender.com` is not an allowed pilot link target.
4. In the signed-in Django account, open **Firebase Auth pilot**. Create a test Firebase identity using a non-real test address and inspect the local emulator UI for its verification action. Return to the app and check verification/linking. The email must match the existing Django test account; no new Django user is created.
5. Exercise reset/sign-out and verify that the app's Django token remains the source of application access. No real email is delivered by the emulator.

## Automated mocked tests

The mocked tests do not require Firebase CLI, emulator, or credentials:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter test test\firebase_auth_pilot_service_test.dart

Set-Location C:\ven-app
.\.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests
```

The Flutter pilot tests use mocked Firebase and HTTP gateways. Django tests cover both mocked verifier outcomes and strict emulator host/project configuration.

## Emulator test evidence

The Auth Emulator was started locally and its configuration endpoint returned HTTP 200. Real emulator REST tests passed registration, sign-in, invalid password, duplicate email, email verification, password reset, and verified ID-token lookup. A separate local WSGI integration used a temporary SQLite database and an actual emulator-issued ID token; Django login/link outcomes passed, including anonymous/unverified/mismatch/invalid-token rejection and user/role/permission preservation. No service-account JSON or production database was used.

No Android emulator/device is installed, so a Flutter FirebaseAuth SDK connection and physical-device flow remain untested. Mocked Flutter tests are not evidence of an emulator SDK connection. The Auth Emulator was stopped after the tests; live Firebase was not accessed.

## Physical Android phone admin-login debug

The admin login debug flow can use the Firebase Auth Emulator directly. The app requires a `superadmin` or `editor` Firebase custom role claim; creating an emulator user alone does not grant admin access. Do not use production accounts or add claims to live Firebase.

For the currently detected Wi-Fi address `10.245.5.213`, start the Auth and Firestore emulators from the repository root:

```powershell
firebase.cmd emulators:start --only auth,firestore --project ven-app-eefd2 --config firebase.phone.json
```

The dedicated phone config binds only those emulator ports to that Wi-Fi address; the regular `firebase.json` remains loopback-only. Keep the phone and computer on the same trusted private network and allow the Firebase CLI through Windows Firewall only for the Private profile. Do not expose these ports on a public network. If the computer's Wi-Fi address changes, update the `host` values in `firebase.phone.json` and the `FIREBASE_EMULATOR_HOST` value in `.vscode/launch.json`.

Firebase CLI 15 requires JDK 21 or newer to run the emulators. The Android Gradle build can continue using its existing JDK 17 configuration.

With the emulators running, select **VEN APP (Firebase emulators on phone)** in VS Code and launch the app on the phone. This enables Firebase Auth and Firestore emulators in this debug build only. A test account must already exist in the Auth Emulator and have an emulator-only `role` custom claim of `superadmin` or `editor`; this setup intentionally does not seed elevated roles or create credentials.

## Safety notes

- The pilot remains hidden unless `FIREBASE_AUTH_PILOT_ENABLED=true` is explicitly supplied.
- The pilot is forcibly disabled in release builds.
- The default emulator config binds loopback only. The separate phone config explicitly binds to the detected private Wi-Fi address; use it only on a trusted private network with the firewall limited to the Private profile.
- `API_BASE_URL` must be local for the link step. Release builds also require HTTPS through the existing `AppConfig` validation; do not enable this pilot in a release build.
- Native Firebase client configuration already exists in the repository and was not changed. Firebase client configuration is not an Admin credential.
- Never put an ID token, password, Admin private key, or service-account JSON in source, preferences, logs, or this guide.
