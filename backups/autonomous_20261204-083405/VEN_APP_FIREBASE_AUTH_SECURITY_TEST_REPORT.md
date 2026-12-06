# VEN APP Firebase Auth Pilot Security Test Report

**Date:** 2026-11-01  
**Scope:** Default-off Flutter Firebase Auth pilot and the existing Django account-link bridge. All Firebase behavior is mocked; no live Firebase operation or real account was used.

## Security behavior covered

| Requirement | Test evidence | Result |
|---|---|---|
| Pilot remains disabled by default and rejects non-local emulator endpoints | Flutter pilot service mock | PASS |
| Firebase registration requests email verification | Flutter pilot service mock | PASS |
| Firebase sign-in handles unverified accounts and requests verification | Flutter pilot service mock | PASS |
| Invalid credentials and disabled Firebase accounts are handled without exposing SDK details | Flutter pilot service mock | PASS |
| Duplicate Firebase email and short passwords are rejected safely | Flutter pilot service mock | PASS |
| Password reset response does not disclose whether an account exists | Flutter pilot service mock | PASS |
| Firebase session is restored from the SDK current user and can be signed out | Flutter pilot service mocks | PASS |
| Unverified Firebase identity is never sent to Django | Flutter mock verifies no HTTP request or ID-token read | PASS |
| Verified Firebase ID token is sent only with the existing Django `Token` authorization | Flutter mock request assertion | PASS |
| Firebase ID token is force-refreshed and never included in an error or log | Flutter mock and sanitized error assertions | PASS |
| Invalid, expired, or revoked token responses are rejected | Flutter HTTP mock returns `401`; Django mock tests exercise invalid, expired, and revoked Admin SDK errors | PASS |
| Email mismatch and duplicate Firebase UID conflicts are rejected | Django endpoint tests plus Flutter `409` response test | PASS |
| Anonymous account-link requests are rejected | Django endpoint test | PASS |
| Linking preserves Django primary key, role, staff/superuser state, and permissions | Django endpoint regression test | PASS |
| One Firebase UID cannot link to multiple Django users; an existing link cannot be replaced | Django endpoint regression tests | PASS |
| Emulator ID tokens cannot be posted to a remote Django host | Flutter mock confirms no remote request | PASS |

The Django endpoint and its revocation-checked verifier were pre-existing dirty-worktree changes, not introduced by this client implementation. This task added the user/authorization-preservation regression test.

## Commands and results

| Command | Result |
|---|---|
| `flutter test test\firebase_auth_pilot_service_test.dart` | Passed: 15 mocked tests. |
| `flutter test` (`flutter_integration`) | Passed: all 42 tests. |
| `.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests` | Passed: 13 tests. |
| `.venv\Scripts\python.exe manage.py test` | Passed: 123 tests. |
| `.venv\Scripts\python.exe manage.py check` | Passed. |
| `.venv\Scripts\python.exe manage.py makemigrations --check --dry-run` | Passed; no model changes detected. |
| `git diff --check` | Passed; only existing line-ending warnings were emitted. |

## Boundaries and limitations

- Tests use a fake Firebase gateway and mocked HTTP; they do not prove Firebase Emulator, Admin credential, email delivery, device, or live-provider behavior.
- The Firebase CLI is not installed/configured in this workspace. The Auth Emulator was not started.
- Django's existing Firebase Admin initialization requires server-side configuration. No Firebase Admin credentials were present in local environment variables; no credentials were requested or read.
- No production Firebase account, database, billing, Firebase Console, Render deployment, or user data was accessed or changed.
