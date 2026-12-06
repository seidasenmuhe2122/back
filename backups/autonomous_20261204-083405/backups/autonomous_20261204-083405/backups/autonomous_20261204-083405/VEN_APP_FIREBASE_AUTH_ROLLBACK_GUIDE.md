# VEN APP Firebase Auth Pilot Rollback Guide

The Firebase pilot is default-off and forcibly disabled in release builds. The existing Django login/register/logout flow remains in place and is the normal application authentication path.

## Immediate disable

Do not pass `FIREBASE_AUTH_PILOT_ENABLED=true` to Flutter. Rebuild/run without that Dart define (or explicitly set it to `false`). The Firebase pilot entry disappears; existing Django authentication and notifications remain available.

## Remove the client pilot

If the pilot is to be removed from source:

1. Preserve all unrelated dirty worktree changes. Do not reset, checkout, stash, or discard the workspace.
2. Remove only the `Firebase Auth pilot` action and its sign-out integration from `flutter_integration/lib/screens/account_screen.dart`.
3. Remove the pilot screen and service files:
   - `flutter_integration/lib/screens/firebase_auth_pilot_screen.dart`
   - `flutter_integration/lib/services/firebase_auth_pilot_service.dart`
4. Remove only the `firebase_auth` dependency from `flutter_integration/pubspec.yaml`, resolve the lockfile with Flutter tooling, and review `pubspec.lock` before accepting changes.
5. Remove the three `FIREBASE_AUTH_*` constants from `flutter_integration/lib/config/app_config.dart`.
6. Remove `test/firebase_auth_pilot_service_test.dart` and only the pilot's user/permission-preservation test from `news/tests.py`.
7. Regenerate Flutter plugin metadata/registrant through the project's normal Flutter package workflow and review the diff. Do not overwrite pre-existing edits in generated or other files.
8. Re-run Flutter/Django tests and `git diff --check`.

The reports may be retained as an audit trail or removed separately if no longer needed.

## Django identity and data

- No production migration or Firebase UID link was applied by this task.
- `accounts/models.py`, the existing `firebase_uid` migration, `news/views.py`, and `news/firebase_auth.py` were already dirty-worktree Firebase bridge changes and were not introduced or modified here. Do not remove or reverse them as an automatic client rollback.
- Do not delete the `firebase_uid` column, clear existing UIDs, modify Django passwords, change roles/permissions, or remove Django authentication without separate review and approval.
- Do not revoke or delete Firebase users from Firebase Console as part of rollback.

No commit, push, deployment, billing change, or live Firebase operation is part of this guide.
