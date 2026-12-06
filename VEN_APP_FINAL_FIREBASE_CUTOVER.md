# VEN APP — Final Firebase-first architecture and cutover guide

**Target:** Firebase Spark + Cloud Firestore for all shared application data; Firebase Hosting for public legal/support pages; Render/Django only for trusted Firebase Cloud Messaging delivery.

## Implemented in this source candidate

- Flutter public news mode is enabled for every build. The mobile application's generic API base URL now resolves to `null`; it cannot silently fall back to Render for article or application data.
- Public article/category/tag reads use Firestore. Admin article/category/tag CRUD, article images, announcements, feedback moderation, dashboard metrics, user profile administration, settings, and audit log reads/writes use Firestore.
- Article cover images are validated, resized and JPEG-compressed before upload. The application and Firestore rules enforce a **900 KiB** binary limit, leaving room below Firestore's 1 MiB document limit for document metadata and indexes. Image bytes are stored at `news/{articleId}/images/cover`; Firebase Storage is not used.
- Article image rendering reads the Firestore binary document directly. A bounded 16-item in-memory future cache avoids repeatedly fetching the same image while limiting memory use.
- Super Admin/Editor checks require both a Firebase Auth `role` custom claim and a matching active `adminRoles/{uid}` Firestore document. Firestore Rules independently enforce authorization. Role claims and `adminRoles` are never editable by the mobile client.
- Editors can manage content and moderate feedback. Super Admin-only operations include settings, user-profile active flags, content deletion and push delivery. User-profile active flags do not disable/delete Firebase Auth accounts; that remains an owner-console operation.
- Render's root URL configuration exposes only `/healthz/` and `/api/v1/admin/notifications/`. The notification gateway verifies revoked/expired Firebase ID tokens, requires verified Super Admin identity, checks the Firestore role document, rate-limits sends in Firestore, uses an idempotency key, sends to the existing `all` FCM topic, and stores campaign history/audit data in Firestore.
- Render no longer requires `DATABASE_URL`, no longer runs SQL migrations during deploy, and ignores relational database configuration in production. The in-memory SQLite fallback is not authoritative or durable.
- Privacy and account/data-request pages are static Firebase Hosting content at `/privacy-policy/` and `/account-deletion/`.
- A one-time additive migration command was added: `python manage.py migrate_legacy_data_to_firestore`. It is dry-run by default, skips existing values, never deletes SQL data, and requires explicit `--apply --confirm-firestore-write --target-project ven-app-eefd2` to write. It does not create Firebase Auth users or change custom claims/administrator roles.
- Added missing `CustomUser.firebase_uid` model field and migration `accounts.0003_customuser_firebase_uid` to restore the legacy Firebase identity link used by the previous account-link flow.

## One-time legacy data migration

Do this from a secured owner workstation, never by running a migration against Render during deployment:

1. Make and verify a full backup of the old relational database.
2. Use a restored/cloned database for the first migration rehearsal. If its schema does not contain `accounts_customuser.firebase_uid`, apply the new `accounts.0003_customuser_firebase_uid` migration to that clone only.
3. Set local environment variables for the clone's `DATABASE_URL`, `FIREBASE_PROJECT_ID=ven-app-eefd2`, and the Firebase Admin service-account JSON secret. Do not place the service-account JSON in source control or this ZIP.
4. Run the dry run and inspect the report:

   ```powershell
   $env:DJANGO_ENV = 'development'
   python manage.py migrate_legacy_data_to_firestore --report firestore-migration-dry-run.json
   ```

5. After reviewing counts and the target project, apply additively:

   ```powershell
   python manage.py migrate_legacy_data_to_firestore --apply --confirm-firestore-write --target-project ven-app-eefd2 --report firestore-migration-applied.json
   ```

6. Verify article counts, category/tag relationships, user records, feedback, settings, image previews and notification history in the app before switching readers to the Firebase-only release. The migration command never deletes or modifies legacy SQL rows. Existing Firestore fields win; only missing fields are filled unless the dangerous `--overwrite` flag is explicitly supplied.

## Firebase and Render deployment

After reviewing the Firestore Rules and migration report, deploy Firebase configuration from the project root:

```powershell
firebase deploy --only firestore:rules,firestore:indexes,hosting
```

Deploy the Render notification gateway separately. Configure the Render secret `FIREBASE_SERVICE_ACCOUNT_JSON` for project `ven-app-eefd2`; keep `DJANGO_SECRET_KEY` generated/secret and `DJANGO_ALLOWED_HOSTS=back-p9qu.onrender.com`. The mobile notification gateway URL must also be `https://back-p9qu.onrender.com`. No SQL database or media disk is required by the notification gateway.

## Release validation still required

This container did not include Flutter/Dart SDK, Django dependencies, Firebase CLI or Firebase Emulator. Therefore this source candidate has **not** been verified by Flutter Analyze, Flutter unit/widget tests, Django tests, Firestore Rules Emulator tests, a signed APK/AAB build, a physical-device regression pass, or live FCM delivery. Do not call it a certified production release until those checks pass.

The release signing key must remain on the owner's workstation. Run `build_release.ps1` there after confirming the existing upload key, AdMob native App ID configuration, app version/build number and Play Console upload certificate. Do not upload a signing key or service-account credential to chat or include it in the release ZIP.
