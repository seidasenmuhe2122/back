# VEN APP Local Auth Integration Test Report

**Date:** 2026-11-01  
**Scope:** Mocked Flutter tests plus real Firebase Authentication Emulator REST/Admin SDK and local Django HTTP integration using isolated temporary test data. No live Firebase credentials, production user accounts, or database.

## Test evidence by test mode

| Test mode | Coverage | Result |
|---|---|---|
| Flutter mocked Firebase gateway and HTTP client | Registration, sign-in, invalid credentials, disabled accounts, duplicate email, verification request/state, reset, sign-out, session restoration, default-off/release guard, nonlocal host rejection, Django token handoff, safe token errors | PASS: 15 pilot tests |
| Flutter regression suite | Existing app suite plus pilot mocks | PASS: all 42 tests |
| Targeted Flutter static analysis | Modified auth/config/screens/tests | PASS: no issues |
| Django mocked verifier tests | Anonymous rejection, verified matching email, unverified/mismatch rejection, invalid/expired/revoked token, UID collision/relink restrictions, ID/role/permission preservation, emulator host/project fail-closed guards | PASS: 16 focused tests |
| Full Django suite | All existing Django tests, including the emulator configuration tests | PASS: 126 tests |
| Firebase Auth Emulator REST | Registration, sign-in, invalid password, duplicate email, verification request/action, reset request/action, sign-in after reset, ID-token lookup | PASS against the local emulator |
| Real emulator token to Django WSGI, isolated SQLite | Admin SDK token verification, local Django login, anonymous rejection, verified matching link, unverified/mismatch/invalid-token rejection, ID/role/staff/permission preservation | PASS; no Firebase service-account credentials |
| Flutter native client / Android device | SDK connection and on-device pilot flows | NOT RUN; no Android emulator/device and no debug APK |
| Live Firebase | Any authentication, Console, production credential, or real account operation | NOT PERFORMED |

## Commands executed

- `flutter pub get` in `flutter_integration`: exit 0, dependencies resolved.
- `flutter analyze lib\config\app_config.dart lib\screens\account_screen.dart lib\screens\firebase_auth_pilot_screen.dart lib\services\firebase_auth_pilot_service.dart test\firebase_auth_pilot_service_test.dart` in `flutter_integration`: exit 0, no issues.
- `flutter test` in `flutter_integration`: exit 0, all 42 tests passed.
- `npm.cmd install --global firebase-tools`: exit 0 after explicit approval; npm reported a Node engine warning for `superstatic@10.0.0` (supported Node 20/22/24; installed Node 26.13.0).
- `firebase.cmd --version`: exit 0, `15.34.2`.
- `firebase.cmd emulators:start --only auth --project ven-app-eefd2`: Auth Emulator started on `127.0.0.1:9099`; local health/config endpoint returned HTTP 200. No login was performed. Emulator stopped after tests.
- Auth Emulator REST script: exit 0; registration, duplicate/invalid credentials, email verification, password-reset request/action, reset-password sign-in, and verified ID-token lookup passed using `example.test` identities.
- `flutter test test\firebase_auth_pilot_service_test.dart`: exit 0, 15 mocked tests passed.
- `.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests`: exit 0, 16 tests passed after emulator configuration changes.
- `.venv\Scripts\python.exe manage.py test`: exit 0, 126 tests passed after emulator configuration changes.
- `.venv\Scripts\python.exe manage.py check`: exit 0, no issues.
- `.venv\Scripts\python.exe manage.py makemigrations --check --dry-run`: exit 0, no model changes.
- Current rerun: `.venv\Scripts\python.exe manage.py test`: exit 0, all 126 tests passed.
- Current reruns: `.venv\Scripts\python.exe manage.py check` and `.venv\Scripts\python.exe manage.py makemigrations --check --dry-run`: both exit 0.
- Current rerun: `git diff --check`: exit 0; Git reported only existing LF-to-CRLF working-copy warnings.
- Actual emulator-backed WSGI integration script: exit 0. Used a temporary SQLite database, test-only Firebase/Django accounts, a real emulator ID token, and the existing DRF login token. HTTP outcomes: login 200; anonymous link 403; verified matching link 200; unverified 403; mismatch 409; invalid token 401. Django ID, role, staff flag, and permissions were asserted unchanged. The temporary database and test accounts were removed.
- `flutter build apk --debug`: an earlier attempt exited 1 after Gradle download reset/DNS errors; the latest retry was manually stopped after a slow partial download, with no APK and no process exit code. See the Android build report.

## Security interpretation

The real local integration proves the Auth Emulator issued the token, Firebase Admin verified it in emulator mode, the existing Django DRF login token was required, and the account-link view enforced verified matching email. Verification/reset OOB actions were exercised through the emulator REST interface; no real email was sent. Flutter's Firebase SDK was not connected to the emulator on a device because the Android runtime is unavailable; Flutter client tests remain mocked. No Firebase Admin service-account value was read, requested, or added.

No production database was used by the local HTTP integration; Django's broader test suite uses Django's isolated test database.
