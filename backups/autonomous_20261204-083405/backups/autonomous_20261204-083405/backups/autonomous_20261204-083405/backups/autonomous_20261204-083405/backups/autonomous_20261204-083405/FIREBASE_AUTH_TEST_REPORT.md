# Firebase Auth and Account-Link Test Report

> **Historical test report:** This records the state on 2026-11-01, before the
> Flutter Firebase Auth implementation. Its `NOT_IMPLEMENTED` findings no
> longer describe the current repository. See
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> for current Auth behavior and verification limits.

**Date:** 2026-11-01
**Status:** Firebase Auth client tests are BLOCKED because the client flow was
not implemented; existing Django account-link tests use mocks.

## Executed commands

All commands below were run in this workspace for this report.

| Command | Result |
|---|---|
| `flutter test` | Passed; all 27 Flutter tests passed. These do not exercise Firebase Auth because `firebase_auth` and its client flow are not implemented. |
| `flutter analyze` | Exit code 1; 19 info-level lints reported, with no errors or warnings. The pre-existing analyzer baseline is preserved, not hidden. |
| `python manage.py test news.tests.FirebaseIdentityLinkTests` | Passed; 12 tests. Firebase Admin verification is mocked. |
| `python manage.py check` | Passed; no issues identified. |
| `python manage.py makemigrations --check --dry-run` | Passed; no model changes detected. |

The targeted Django suite covers existing-account authentication, matching
verified email, idempotent same-UID linking, email mismatch, duplicate UID,
already-linked account conflict, invalid/expired/revoked token responses,
missing Firebase Admin configuration, malformed token input, and that
Firebase Admin verification is invoked with revocation checking.

These are mocked verifier tests, not Firebase Emulator or live Firebase
results. The expired/revoked cases use Admin SDK exception objects. No
actual Firebase ID token was obtained, and no account was linked.

## Feature verification status

| Feature/test | Status | Evidence or blocker |
|---|---|---|
| Flutter email/password sign-in and failure handling | NOT_IMPLEMENTED | No Firebase Auth client dependency or flow. |
| Registration validation and Firebase account lifecycle | NOT_IMPLEMENTED | Existing Django registration remains the only registration flow. |
| Email verification/password recovery | NOT_IMPLEMENTED | No client flow; Firebase Console provider/action settings unavailable. |
| Firebase logout/token refresh/session restore | NOT_IMPLEMENTED | No Firebase Auth client integration. |
| Flutter account-link success/failure, email mismatch, duplicate prevention | BLOCKED | No client Firebase ID token; existing behavior is covered in Django mocks only. |
| Network interruption and retry behavior for Firebase linking | NOT_IMPLEMENTED | No Firebase client linking flow exists. |
| Existing Django account-link endpoint | TESTED_WITH_MOCKS | 12 targeted Django tests passed. |
| Flutter suite and existing behavior | TESTED_WITH_MOCKS | 27 tests passed; the suite uses normal Flutter test infrastructure, not Firebase Emulator. |
| Firebase Emulator | NOT_IMPLEMENTED | Emulator Suite is not configured or installed in this workspace. |
| Live Firebase | BLOCKED | No Firebase Console session/provider confirmation or usable project credentials. |
| Full Django suite | NOT_RUN | Only the requested account-link regression tests, checks, and migration check were run in this attempt. |

## Unexecuted validation

- `dart format`: no Dart files were changed, so formatting was not run.
- Firebase Emulator or live Firebase tests: not run; do not infer provider
  configuration, email delivery, token lifecycle, or device behavior from
  mocked tests.
- No production deployment, billing change, Firebase Console change, or
  production database migration was performed.
