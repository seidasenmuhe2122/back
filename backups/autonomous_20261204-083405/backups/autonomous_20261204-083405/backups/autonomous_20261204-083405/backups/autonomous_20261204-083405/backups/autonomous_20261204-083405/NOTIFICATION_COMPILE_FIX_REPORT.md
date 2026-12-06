# Notification Compile Fix Report

**Date:** 2026-11-01

**Project:** `flutter_integration`

## Original error

The initial `flutter analyze` reported two errors at
`lib/services/notification_service.dart:28`:

1. `Const variables must be initialized with a constant value. Try changing the initializer to be a constant expression`
2. `The constructor being called isn't a const constructor. Try removing 'const' from the constructor invocation`

The same initial analysis also reported an unused-field warning for
`_tokenRefreshSubscription` at line 34. No Dart stack trace was produced;
these were static analyzer diagnostics.

## Root cause and API compatibility

The project resolves `flutter_local_notifications` **22.3.3** and
`firebase_messaging` **17.0.1** in `pubspec.lock`. The installed
`flutter_local_notifications` 22.3.3 API declares
`FlutterLocalNotificationsPlugin()` as a factory constructor, not a `const`
constructor. The notification service incorrectly initialized it in a
`static const` field. A const initializer cannot invoke that factory.

## Files changed and fix

- `flutter_integration/lib/services/notification_service.dart`
  - Changed `_localNotifications` from `static const` to `static final`, which
    supports the package's factory constructor while retaining the same shared
    plugin instance.
  - Removed the unused `_tokenRefreshSubscription` field and its assignment;
    the existing FCM token-refresh listener registration and callback remain.
- `flutter_integration/test/notification_service_test.dart`
  - Added a focused test that verifies valid article taps are emitted and
    available as the initial article ID, and invalid IDs are ignored.
- `NOTIFICATION_COMPILE_FIX_REPORT.md`
  - Added this report.

No notification UI, colors, navigation, Firebase integration, Django API
authority, authentication, user data, preferences, notification recipients,
permissions, dependencies, or SDK constraints were changed.

## Commands run and results

All Flutter commands used Flutter **3.47.9 stable / Dart 3.13.7**.

| Command | Result |
|---|---|
| Initial `flutter analyze` | Exit 1; reported the two compile errors above, one unused-field warning, and 19 info-level lints. |
| `dart format lib/services/notification_service.dart test/notification_service_test.dart` | Passed; formatted the test file. Repeated after the final source edit; no further formatting changes. |
| `flutter test test/notification_service_test.dart` | Passed; focused notification-service regression test passed. |
| `flutter analyze` after fix | Exit 1; **no errors or warnings**, but 19 info-level lints remain across existing app files and deprecated FCM token APIs. Flutter reports `19 issues found`; the nonzero exit is retained here rather than described as a clean analyzer pass. |
| `dart analyze lib/services/notification_service.dart test/notification_service_test.dart` | Exit 0; five info-level deprecation notices for existing `onTokenRefresh`, `getToken`, and `deleteToken` usage. |
| `flutter test` | Exit 0; all tests passed, including the new notification-service test. |
| `git diff --check` | Exit 0; no whitespace errors. Git emitted line-ending conversion notices for existing generated files. |

The deprecated FCM token APIs were deliberately retained: migrating them is
outside the compile fix and could alter device-token handling used by the
existing Django registration flow.

## Remaining issues

- The full `flutter analyze` command remains nonzero because it reports 19
  info-level lints. These include existing BuildContext/deprecation/style
  notices and deprecated FCM token API notices. There are no analyzer errors
  or warnings after the fix.
- The entire Flutter test suite passes.
- The worktree already contained unrelated changes, including changes to
  `pubspec.yaml` and `pubspec.lock`; they were not edited or reverted for this
  task. No Django/backend files were changed, so Django tests/checks were not
  run.
