# VEN APP Firebase Authentication Pilot Report

## Baseline before implementation

**Date:** 2026-11-01  
**Firebase project:** `ven-app-eefd2`  
**Flutter app identity:** `com.venapp.app`  
**Environment:** Existing local worktree; no Firebase Console, deployed resources, billing, or production data accessed.

### Existing authentication flow

- Flutter's `AuthScreen` signs in through `POST /api/login/` or registers through `POST /api/register/`.
- Django REST Framework issues the application's existing token. Flutter stores that token with `flutter_secure_storage`; `AccountScreen` restores the session by reading it and loading `GET /api/me/`.
- Flutter signs out through `POST /api/logout/` and clears its local DRF token. Django continues to own user IDs, roles, permissions, and authorization.
- Firebase Core and Messaging are initialized by the existing notification service. The Flutter manifest did not contain `firebase_auth`; Firebase Authentication was not wired into the UI.
- The client/native Firebase configuration already identifies the project and the Android/iOS application identity. No Firebase Auth provider setting was verified.

### Existing account-linking behavior

The pre-existing, uncommitted Django pilot changes add a unique nullable `CustomUser.firebase_uid`, its migration, and `POST /api/firebase/link/`. The endpoint requires an authenticated Django user, verifies the Firebase ID token with revocation checking, requires `email_verified`, matches the verified email to the existing Django account (case-insensitive, matching the current policy), and prevents UID collisions or changing an existing link. It does not create Django users or change the Django primary key. Existing mocked tests cover these controls.

### Files anticipated for the client pilot

- `flutter_integration/pubspec.yaml` and `pubspec.lock`: add the Firebase Auth SDK dependency.
- `flutter_integration/lib/config/app_config.dart`: default-off pilot and emulator-only connection settings.
- New `flutter_integration/lib/services/firebase_auth_pilot_service.dart`: encapsulate Firebase email/password operations and authenticated Django linking.
- New `flutter_integration/lib/screens/firebase_auth_pilot_screen.dart`: pilot sign-in, registration, verification, reset, and linking states.
- `flutter_integration/lib/screens/account_screen.dart`: expose the pilot only when explicitly enabled and sign Firebase out with the existing application sign-out.
- `flutter_integration/test/`: mocked Firebase gateway and Django handoff coverage.
- `news/tests.py`: assert linking preserves the existing Django identity and authorization data.
- This report and the requested security-test, emulator-setup, and rollback reports.

No Django endpoint or user-model change is anticipated unless validation exposes a security or compatibility gap in the existing bridge.

### Security and compatibility considerations

- The account-link endpoint requires a Django application token; Firebase sign-in alone must not grant a Django session. The pilot therefore runs only from an already authenticated Django account.
- Firebase registration creates only a Firebase identity. Linking still requires a verified email matching an existing Django account; this pilot does not create or migrate Django users.
- Keep the existing Django login/register path as the default. Firebase Auth must be both default-off and explicitly pointed at the local Authentication Emulator before an operation can occur, preventing accidental live authentication.
- Firebase ID tokens must be sent only in the authenticated HTTPS/local-development link request, never persisted or logged. Django remains authoritative for user identity, status, roles, permissions, and access.
- The `firebase_uid` field and migration are already uncommitted worktree changes. Preserve them and all unrelated dirty files.
- The Flutter project's baseline includes unformatted pre-existing changes and analyzer info diagnostics; avoid sweeping formatting or lint cleanup.

### Baseline commands and results

| Command | Baseline result |
|---|---|
| `flutter test` (`flutter_integration`) | Passed: 27 tests. |
| `flutter analyze` (`flutter_integration`) | Exit 1: 19 pre-existing info-level lints; no errors or warnings. |
| `dart format --output=none --set-exit-if-changed` on the existing auth files | Exit 1: reports five pre-existing files would be formatted; no files were changed. |
| `python manage.py test news.tests.FirebaseIdentityLinkTests` using system Python | Could not start: Django is not installed for the system interpreter. |
| `.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests` | Passed: 12 tests. |
| `.venv\Scripts\python.exe manage.py check` | Passed: no issues. |
| `.venv\Scripts\python.exe manage.py makemigrations --check --dry-run` | Passed: no model changes detected. |

These are pre-implementation results. Emulator and live Firebase authentication were not run.

## Implementation result

**Status:** Implemented as a default-off, local-emulator-only client pilot.  
**Firebase Auth dependency:** `firebase_auth` 7.0.1, compatible with the repository's existing `firebase_core` 5.1.0.

### Implemented features

- Added compile-time configuration `FIREBASE_AUTH_PILOT_ENABLED` (default `false`), emulator host/port, and an explicit allowlist of local emulator hosts. No Auth call is made unless the pilot is enabled and a local emulator host is provided.
- Added a dedicated Firebase Auth service for email/password sign-in, test-account registration, email verification, password reset, session restoration, Firebase sign-out, token refresh, and Django linking.
- Added an opt-in pilot screen from the already authenticated Django account. It reuses the app's existing account design patterns and leaves the existing Django login/register screen unchanged.
- Registration/sign-in does not link an unverified identity. Once verified, the client obtains a fresh Firebase ID token and sends only that token to the existing link endpoint with the existing Django DRF token.
- The pilot client rejects non-local Django API hosts, including the default Render URL. Firebase ID tokens and passwords are not persisted or logged. The screen does not determine roles or privileges.
- Firebase link/logout does not replace or mint a Django session. Existing Django token authentication, user ID, role, status, permissions, and authorization remain authoritative.
- Added a Django regression test that confirms successful linking preserves the existing Django primary key, role, staff/superuser status, and permissions.

### Authentication and account-link flow

1. User signs in or registers with the existing Django flow. Django issues the existing DRF token, stored in Flutter secure storage as before.
2. With the pilot explicitly enabled, the authenticated user opens **Firebase Auth pilot** from `AccountScreen`.
3. Flutter signs in/registers with Email/Password through the local Auth Emulator. Registration and unverified sign-in request verification; the user must verify before linking.
4. Flutter refreshes the Firebase ID token and POSTs it to the existing `/api/firebase/link/` endpoint with `Authorization: Token <existing Django token>`.
5. Django verifies the ID token and revocation where supported, requires a verified email matching the authenticated existing Django user, and enforces UID uniqueness and no relinking. The endpoint does not change the Django primary key or issue a new app session.
6. Flutter continues to use the existing Django token for app access. Firebase claims never determine roles or permissions.

### Exact implementation files

Added or changed by this implementation, on top of pre-existing uncommitted changes:

- `flutter_integration/pubspec.yaml`
- `flutter_integration/pubspec.lock`
- `flutter_integration/lib/config/app_config.dart`
- `flutter_integration/lib/screens/account_screen.dart`
- `flutter_integration/lib/screens/firebase_auth_pilot_screen.dart` (new)
- `flutter_integration/lib/services/firebase_auth_pilot_service.dart` (new)
- `flutter_integration/test/firebase_auth_pilot_service_test.dart` (new)
- `news/tests.py` (one new authorization-preservation test)
- `VEN_APP_FIREBASE_AUTH_PILOT_REPORT.md`
- `VEN_APP_FIREBASE_AUTH_SECURITY_TEST_REPORT.md`
- `VEN_APP_FIREBASE_AUTH_EMULATOR_SETUP.md`
- `VEN_APP_FIREBASE_AUTH_ROLLBACK_GUIDE.md`

Flutter package resolution also refreshed `flutter_integration/.dart_tool/package_config.json`, `flutter_integration/.dart_tool/package_graph.json`, `flutter_integration/.dart_tool/version`, `flutter_integration/.flutter-plugins-dependencies`, and `flutter_integration/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` for the newly added Auth plugin. Those generated files already had worktree edits before this task; their changes were preserved.

The existing Firebase UID model/migration, Django link endpoint/verifier, native Firebase configuration, application IDs, notification service, Django login/register/logout endpoints, and UI theme/navigation were not changed by this implementation.

### Final validation

| Command | Result |
|---|---|
| `flutter test` (`flutter_integration`) | Passed: all 42 tests. |
| `flutter test test\firebase_auth_pilot_service_test.dart` | Passed: 15 mocked tests. |
| Targeted `flutter analyze` on all changed Flutter source/test files | Passed: no issues found. |
| `.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests` | Passed: 13 tests. |
| `.venv\Scripts\python.exe manage.py test` | Passed: 123 tests. |
| `.venv\Scripts\python.exe manage.py check` | Passed. |
| `.venv\Scripts\python.exe manage.py makemigrations --check --dry-run` | Passed; no changes detected. |
| `git diff --check` | Passed; Git emitted only line-ending warnings for pre-existing generated files. |
| `dart format --output=none --set-exit-if-changed` on touched Flutter files | New pilot source and test files are formatted. The whole touched-file check still reports pre-existing formatting in `app_config.dart` and `account_screen.dart`; no bulk formatting was applied. |
| `flutter build apk --debug` | Blocked: Gradle wrapper download failed because `services.gradle.org` was unreachable; no Android APK was built. |

### Limitations and manual setup

- Firebase CLI is not installed/configured. Mocked tests passed; the Firebase Auth Emulator was not run.
- No Firebase Console, live Firebase Auth account, Firebase Admin credential, Render operation, production data, billing, or deployed resource was accessed or changed.
- A local Firebase Admin configuration is still needed to run the existing Django verifier against emulator tokens. The local environment had no Firebase project/service-account variables; tests used a mocked verifier instead.
- Firebase provider settings and email action templates in Firebase Console are unverified. Emulator testing should use the setup in `VEN_APP_FIREBASE_AUTH_EMULATOR_SETUP.md`.
- The Android native build could not be completed due the unavailable Gradle distribution. iOS build/device validation was not run.
- No commit, push, deploy, production migration, or user-account migration occurred.
