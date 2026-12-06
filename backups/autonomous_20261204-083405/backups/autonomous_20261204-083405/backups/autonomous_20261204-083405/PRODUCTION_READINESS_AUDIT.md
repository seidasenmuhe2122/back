# VEN APP production readiness audit — 2026-11-30

## Current artifact status

This directory is a **Firebase-first release-candidate source working copy**, not a certified production release.

### Source changes implemented

- Firestore is now the Flutter production data plane for public news, categories, tags, article images, announcements, feedback, dashboard data, user profile records, app settings and audit logs.
- Render/Django URL routing is narrowed to health check and the protected notification gateway. Production settings no longer require or use a relational database. Static privacy/account request pages are configured for Firebase Hosting.
- Firestore Rules and indexes have been expanded for Super Admin/Editor authorization, article/image CRUD, feedback, user profile active flags, settings, analytics, audit logs, announcements, notification history and migrated read-only legacy collections.
- Added additive legacy SQL-to-Firestore migration command with dry-run default and explicit write confirmation.
- Article image upload is constrained to 900 KiB after compression to stay below Firestore's 1 MiB document cap.

### Checks actually run in this container

- Python `compileall`: passed for the source tree and migration command.
- `firebase.json` and `firestore.indexes.json`: parsed as valid JSON.
- Android/iOS XML and plist files: parse validation was performed on the current source tree where applicable.
- No signing keys, key.properties, `.env` secrets or Firebase Admin service-account JSON are included in the candidate archive.

### Checks not run / release blockers

- Flutter Analyze and Dart formatting: not run; Flutter/Dart SDK unavailable.
- Flutter unit/widget/integration tests: not run.
- Django tests and Django system checks: not run; Django dependencies are unavailable in this container.
- Firestore Security Rules compilation and Emulator tests: not run; Firebase CLI/Emulator unavailable.
- Legacy database export/migration: not run; no production database or Firebase Admin credentials were supplied to this workspace.
- Firebase Hosting/Firestore deployment and Render deployment: not performed.
- Signed APK/AAB build and SM-A066B device regression tests: not run.
- Live FCM delivery and Android/iOS notification permission behavior: not verified.

## Release decision

**Not yet approved for production.** The architecture and source code have been changed toward the requested Firebase-first design, but migration and external SDK/emulator/build/device validation remain mandatory. Existing SQL data has not been deleted or modified, and no production Firebase Rules, Hosting or Render deployment was performed.
