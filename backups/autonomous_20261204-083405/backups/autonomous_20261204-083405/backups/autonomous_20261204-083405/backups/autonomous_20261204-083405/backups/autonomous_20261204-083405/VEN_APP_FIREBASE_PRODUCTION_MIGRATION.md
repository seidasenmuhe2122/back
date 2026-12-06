# VEN APP Firebase Production Migration

> **Historical report:** This assessment describes an earlier migration
> baseline and is superseded by the owner's Spark-only decision and the current
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> and [FIREBASE_MIGRATION_STATUS.md](./FIREBASE_MIGRATION_STATUS.md). Its
> statements that the Flutter Firebase Auth and Firestore client integrations
> are absent were accurate only for the assessment date below. No deployment,
> billing change, or production data operation is authorized by this report.

**Status:** Not migrated; production cutover is blocked.  
**Assessment date:** 2026-11-02.  
**Firebase project ID in client configuration:** `ven-app-eefd2`.

## What was inspected

- Flutter screens, API services, app configuration, platform Firebase setup,
  Android manifest/build configuration, and existing tests.
- Django models, API routes, authentication/linking code, notification
  handling, database settings, Render deployment manifest, and migrations.
- Existing migration/mapping reports, `firebase.json`, Firestore rules, and
  Storage rules.
- The Android app on a physical Samsung Galaxy A06 5G and the publicly
  configured API host. No Firebase production data or secrets were read.

The detailed Django model mapping is in
[VEN_APP_DJANGO_TO_FIREBASE_MAPPING.md](./VEN_APP_DJANGO_TO_FIREBASE_MAPPING.md).
The prior phased design is in
[VEN_APP_FIREBASE_PRODUCTION_MIGRATION_PLAN.md](./VEN_APP_FIREBASE_PRODUCTION_MIGRATION_PLAN.md).

## Current architecture and evidence

- Flutter still uses Django REST endpoints for articles, categories, login,
  registration, profiles, feedback, application settings, and notification
  preferences/history/device registration. Local bookmarks, reading history,
  language, and font-size settings remain on-device.
- Firebase Core and Firebase Messaging are initialized in the mobile client.
  Push-token registration and notification records still use Django APIs.
- Firebase Auth has an opt-in pilot, guarded for local-emulator development;
  it is disabled in release builds. Firestore and Storage client integrations
  are absent.
- Android and iOS Firebase client files identify project `ven-app-eefd2`;
  their application identifiers match `com.venapp.app`. This verifies file
  contents only, not project ownership, enabled products, deployed rules, or
  billing plan.
- Firestore rules permit public reads of published articles/categories/tags,
  limited owner/admin profile reads, owner notification-preference writes,
  and owner read-marker updates. Other access defaults to deny. Storage rules
  deny all access.
- The Firebase CLI is installed but not authenticated. Project-level Firebase
  configuration, live Firestore/Storage resources, Authentication providers,
  deployed rules, messaging configuration, and the project's plan could not be
  independently verified.
- The mobile API's debug default points to `ven-app.onrender.com`. Live probes
  on 2026-11-02 found that host serves the VEN web frontend; `/api/articles/`,
  `/api/categories/`, `/api/settings/1/`, and `/healthz/` returned HTTP 404.
  This is not a working mobile API endpoint.
- Django uses `DATABASE_URL` if set and otherwise falls back to local SQLite.
  The Render manifest declares `DATABASE_URL` as externally supplied. No
  production database or data inventory was inspected or migrated.

## Migration decision

No wholesale Django-to-Firestore migration is safe or ready to run. The
existing domain contains relational authorization, editorial workflows,
moderation, auditing, notification delivery, and admin/reporting behavior.
No live record counts, database backup, Firestore database, deployed
authorization rules, or parity test environment were available. Django models,
migrations, user identities, and existing data have not been deleted or
rewritten.

Use Firebase Authentication only after the trusted server-side identity bridge,
duplicate-account policy, role source, account recovery, and legacy-account
linking are validated. Keep privileged role assignment, article moderation,
notification delivery, audit records, and other trusted business operations
server-side. Do not copy Django role data into client-writable profiles.

## Safe work completed

- Release API resolution no longer defaults to Render. Debug builds may still
  use the Render preview host for testing; release builds require an explicit
  API URL and treat Render hosts as unconfigured.
- Android App Links use a build-time host; release Gradle configuration rejects
  missing or Render App Link hosts.
- The app retains local cached content and reports an unconfigured production
  API rather than claiming the device is offline.
- The existing Firestore and Storage rules were loaded by their local
  emulators without deploying or changing remote rules.

## Remaining phases and approval gates

1. Owner confirms the intended canonical production API/domain and the Firebase
   Console project, provider, database, rules, and plan settings.
2. Inventory and back up the authoritative Django database and media; record
   model-by-model counts and identity relationships before any migration.
3. Implement and test a trusted Firebase-ID-token bridge and preserve Django
   authorization and account-link protections during transition.
4. Choose a server runtime for privileged business logic. Cloud Functions,
   Cloud Run, and Cloud SQL are not available under a strict Spark-only/no
   billing-change constraint; do not enable billing or deploy them.
5. Design Firestore collections only for features with explicit ownership,
   query/index requirements, conflict behavior, migration/rollback plans, and
   tested security rules. The current rules are not a complete replacement for
   Django's authorization.
6. Cloud Storage for Firebase requires Blaze under Firebase's current
   documentation; no Storage bucket or upload integration was created.
7. Perform a reversible, owner-approved migration only after a verified backup
   and reconciliation plan; no production writes, migration, or deployment
   were performed.

## Production status

**Not production-ready.** Firebase Authentication, Firestore, Storage, and
server-side business services are not verified as configured for production.
The current public API host does not serve the mobile API routes. No production
data was migrated, no billing was enabled, and no service was deployed.
