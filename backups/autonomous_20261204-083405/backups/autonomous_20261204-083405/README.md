# VEN APP

Flutter news and information application for Android and iOS.

## Final target architecture

- **Firebase Authentication:** protected administrator sign-in.
- **Cloud Firestore (Firebase Spark):** public articles, categories, tags, article image bytes, announcements, user profile records, legacy bookmarks for Firebase-linked accounts, settings, feedback, analytics, audit records and notification campaign history.
- **Firebase Cloud Messaging:** delivery to the existing opt-in `all` topic.
- **Firebase Hosting:** public privacy policy, account/data request page and support landing page.
- **Render/Django:** only the protected FCM notification gateway plus health check. The Render service does not host the app's article API, admin CRUD, user/profile API, public pages, media or SQL database.

Device-specific settings such as theme, language, font size, current reader bookmarks and reading history remain local to the device because the current public reader flow has no reader sign-in. Legacy SQL bookmarks are preserved in Firestore only for accounts already linked to a Firebase UID. These device preferences are not stored on Render.

## Firestore security model

Super Admin and Editor access requires both a Firebase Auth custom claim (`role`) and a matching active `adminRoles/{uid}` Firestore record. Firestore Security Rules repeat the checks; client-side checks are only for UX. The mobile app cannot grant roles or edit `adminRoles`. Provision or revoke administrator custom claims from the owner-controlled Firebase Console/Admin SDK process.

Editors can manage editorial content and moderate feedback. Super Admin-only actions include app settings, user-profile active flags, deletion and push-notification delivery. A profile active flag does not disable/delete the Firebase Authentication identity; that operation remains an owner-console action.

## Article images

Firebase Storage is not used. The admin image picker compresses selected images to JPEG and enforces a 900 KiB binary maximum before writing to `news/{articleId}/images/cover`. Firestore Rules enforce the same size bound. The 900 KiB cap leaves room below Firestore's 1 MiB document limit for metadata and document overhead. Images are rendered directly from Firestore binary documents.

## One-time migration from the old SQL database

The migration command is additive and dry-run by default:

```powershell
$env:DJANGO_ENV = 'development'
python manage.py migrate_legacy_data_to_firestore --report firestore-migration-dry-run.json
```

After backing up the old database, rehearsing against a restored clone, confirming the Firebase Admin service account and checking the dry-run report, explicitly apply to the intended project:

```powershell
python manage.py migrate_legacy_data_to_firestore --apply --confirm-firestore-write --target-project ven-app-eefd2 --report firestore-migration-applied.json
```

The command skips existing Firestore fields, does not delete or modify SQL records, does not create Firebase Auth accounts, and does not change admin roles or custom claims. If the legacy database lacks `firebase_uid`, apply `accounts.0003_customuser_firebase_uid` to a backed-up clone before running the migration. See [VEN_APP_FINAL_FIREBASE_CUTOVER.md](VEN_APP_FINAL_FIREBASE_CUTOVER.md) for full steps.

## Firebase deployment

Review Firestore Rules, indexes and the migration report, then deploy from the project root:

```powershell
firebase deploy --only firestore:rules,firestore:indexes,hosting
```

Firebase Hosting serves:

- `https://ven-app-eefd2.web.app/privacy-policy/`
- `https://ven-app-eefd2.web.app/account-deletion/`
- `https://ven-app-eefd2.web.app/terms-of-service/`

These pages are configured in this project but were not deployed from this workspace.

## Render notification gateway

`render.yaml` provisions a stateless Python service with no `DATABASE_URL` and no migration step. Configure the secret `FIREBASE_SERVICE_ACCOUNT_JSON` in Render for Firebase project `ven-app-eefd2`. `DJANGO_SECRET_KEY` must remain generated/secret and `DJANGO_ALLOWED_HOSTS` must match the approved Render host. Only these paths are exposed:

- `GET /healthz/`
- `GET/POST /api/v1/admin/notifications/`

The gateway verifies a non-revoked, verified Super Admin Firebase ID token and Firestore role record, applies a Firestore-backed rate limit/idempotency check, sends FCM to topic `all`, and stores campaign/audit records in Firestore.

## Build and verification

- Android application ID: `com.venapp.app`
- iOS bundle ID: `com.venapp.app`
- App display name: `VEN APP`
- Version/build: `1.0.0+1` (update before the first Play release as appropriate)
- Android minimum SDK: 24

Run the release validation/build script on the owner's workstation with the installed Flutter SDK and existing local signing configuration:

```powershell
.\build_release.ps1
```

The upload keystore, `key.properties`, Firebase Admin service-account JSON and other private credentials are intentionally excluded from source archives. Never send them in chat or commit them. Confirm the existing upload certificate against Play Console before uploading the AAB.

## Current verification status

This workspace has passed Python syntax compilation and JSON/XML parsing checks. Flutter Analyze/tests, Django tests, Firestore Rules Emulator tests, live migration, Firebase/Render deployment, signed APK/AAB generation and physical-device/FCM regression tests have **not** been run in this container because the required SDKs, dependencies, emulators, credentials and signing setup are not available here. This is a release-candidate source working copy, not a certified production release. See [PRODUCTION_READINESS_AUDIT.md](PRODUCTION_READINESS_AUDIT.md).
