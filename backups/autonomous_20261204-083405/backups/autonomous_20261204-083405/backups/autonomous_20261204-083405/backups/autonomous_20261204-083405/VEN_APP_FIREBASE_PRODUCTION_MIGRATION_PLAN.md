# VEN APP Firebase-First Production Migration Plan

**Assessment date:** 2026-11-01
**Mode:** READ-ONLY assessment; no application, Firebase, billing, production, or data changes made.
**Targets:** Android/iOS `com.venapp.app`; Firebase project `ven-app-eefd2`; Flutter 3.47.9 / Dart 3.13.7.
**Owner-stated constraints:** Firebase Spark is current; Email/Password is enabled and email templates have been reviewed; Render is preview/testing only. These console/plan assertions were supplied by the owner and were not independently checked in Firebase or Google Cloud Console.

## Executive assessment

VEN APP currently consists of a Flutter mobile client, a Django-rendered public site and Django REST API/admin, relational Django models, local filesystem media, and Firebase Cloud Messaging delivery initiated by Django. The Flutter client uses Django username/password and stores a Django REST Framework token; Firebase Auth is not currently a Flutter dependency. An additive Django `firebase_uid` field and a revocation-checked account-link endpoint already exist in the worktree, but the client does not call it.

The safest Firebase/Google Cloud destination is **not** a direct client rewrite of all Django behavior. Keep the existing business authorization and transactions on a trusted server while migrating infrastructure and identity in reversible stages:

1. Firebase Authentication for identity; server-side verified Firebase ID tokens for API identity.
2. Move Django/API/admin from preview-only Render to Cloud Run and its relational database to Cloud SQL for PostgreSQL, preserving transactional semantics and the existing admin while they are ported.
3. Use Cloud Storage for media only after explicit Blaze authorization; Firebase Storage buckets require Blaze as of 2026-02-03, so this part cannot be delivered on Spark.
4. Evaluate Firestore for carefully selected document-shaped reads and/or new features, not as an untested wholesale replacement for relational records and admin reports. A full Firestore cutover is a separate high-complexity project.
5. Keep FCM, and add App Check, Analytics, Crashlytics, and Remote Config only after privacy, abuse, and rollout controls are reviewed.

This architecture remains Firebase-first at the identity/client edge and uses compatible Google Cloud services for trusted production compute and relational workloads. It does **not** imply that Django or Cloud SQL are Firebase products. If “Firebase-first” requires eliminating Django itself, a separately funded server/admin rewrite is required. No migration is complete or production-ready based on this assessment.

## Current inventory and evidence

### Flutter

- Screens: home/article detail, login/register, account/profile, settings, feedback, bookmarks, notification history.
- API-backed services: articles/categories, Django auth/profile, feedback, remote settings/app update/ad settings, notification device registration/preferences/history/read state.
- Local services: bookmarks, reading history, font size, language, deep links, text-to-speech, share, review prompts, ad consent/management.
- Firebase: `firebase_core` and `firebase_messaging`; notification service initializes Firebase and receives/sends FCM tokens. `firebase_auth`, Firestore, Firebase Storage, App Check, Analytics, Crashlytics, and Remote Config are not in the Flutter manifest/lockfile.
- Flutter has platform configuration files for Firebase and app identifiers match the stated `com.venapp.app`. Their presence does not prove that the corresponding Firebase products/resources or Console settings exist.
- The repository has `firebase.json`, `firestore.rules`, and `storage.rules`. The checked-in Firestore rules permit public category/tag reads and published article reads, limited owner/admin profile reads, owner preference writes, and read-marker updates; all other writes default-deny. The Storage rules deny all reads/writes. These files are untracked in the current worktree and their deployed state, emulator validation, and current project rules are **UNVERIFIED**. The Firestore role path reads a signed `request.auth.token.role` claim; who issues/refreshes this claim is **UNVERIFIED**.

### Django

- `CustomUser` has subscriber/author/editor/superadmin roles and `firebase_uid`; its save logic maps roles to staff/superuser and Django permissions. Django auth groups, permissions, sessions, and DRF tokens also exist.
- The `news` app contains editorial content, relationships, analytics, settings, feedback, moderation, notification, newsletter, and audit records. Full model-by-model mapping is in [VEN_APP_DJANGO_TO_FIREBASE_MAPPING.md](./VEN_APP_DJANGO_TO_FIREBASE_MAPPING.md).
- Django owns login/register/logout/profile, the Firebase link endpoint, public article/category/tag/settings APIs, feedback, dashboard/analytics, notification devices/preferences/history/read status, Django admin, and public server-rendered pages.
- Article/gallery/logo files are stored using Django filesystem storage (`MEDIA_ROOT`). In production, Django serves the web app, while WhiteNoise serves static files.
- Article creation currently creates a pending article-notification record through a Django post-save signal. FCM sends occur synchronously from Django admin actions; delivery state is written to relational records. No Celery/RQ/Cloud Tasks/Cron scheduler is present in the inspected project. Newsletter admin can mark broadcasts as sent; a delivery integration was not found.
- Render configuration is explicitly a free preview service. It references `DATABASE_URL` and a Firebase Admin service-account secret as external configuration. Secret values were not inspected.

### Validation baseline

- Flutter SDK: `flutter --version` verified Flutter 3.47.9 stable / Dart 3.13.7.
- Latest checked Flutter suite: 27 tests pass. `flutter analyze` exits 1 with 19 info-level lints, no errors or warnings.
- Targeted Django Firebase account-link suite: 12 tests pass with a mocked Firebase verifier. `manage.py check` and `makemigrations --check --dry-run` pass. These are not live Firebase or production verification.

## Phases, gates, complexity, and test exit criteria

| Phase | Scope and exit gate | Plan/billing | Complexity |
|---|---|---|---|
| 0. Owner decisions and baseline | Confirm data inventory/counts, current production host/database/storage and backups, privacy/legal requirements, regions/RPO/RTO, admin operators, target architecture, Firebase project ownership/IAM, and signed billing gates. No resource changes. | Spark; no billing change. | Medium |
| 1. Spark-compatible client foundation | In a non-production test environment: Firebase Auth email/password with verified email; preserve Django login as a transition path; link only an already-authenticated Django account via Firebase ID token to the existing endpoint. Add Auth restoration/refresh, App Check in monitoring mode, opt-in Analytics/Crashlytics, and non-security Remote Config. Keep current Django business APIs, data, admin, and FCM. Do not write roles/permissions from the client. Firebase project/provider setup is owner-authorized and must be confirmed. | Auth/FCM/App Check/Analytics/Crashlytics/Remote Config are Spark-compatible within quotas. Firestore may be evaluated within free quota, but avoid putting canonical production data there during this phase. | Medium–High |
| 2. Google Cloud preview parity | Reproduce Django + relational database + static/media + secrets + logs in a non-production Google Cloud environment. Cloud Run can host the existing Django application; Cloud SQL preserves relational models. Test IAM, private connectivity, backups, TLS, migrations, observability and restore. Render remains preview only and no production cutover occurs. | Cloud Run/Cloud SQL/Secret Manager/build artifacts require a linked billing account or billable GCP setup; owner authorization is a hard prerequisite. Never enable Blaze automatically. | High |
| 3. Auth/API bridge | Deploy a non-production Cloud Run API validating Firebase ID tokens server-side, account status, issuer/audience, and revocation as required; keep Django DB/user IDs and roles canonical. Ensure old DRF sessions can be invalidated/revoked on a designed schedule. Exercise account-link conflict and recovery. | Cloud Run/Cloud SQL billing gate; Firebase Auth limits apply. | High |
| 4. Media storage | Migrate article covers/gallery images and branding assets into Cloud Storage using deterministic object names, metadata, checksums, content types and least-privilege access. Keep database references dual-readable until reconciliation/rollback window closes. | **Blaze required for Firebase Storage** (since 2026-02-03); explicit owner billing approval required. Cloud Storage free usage is not a Spark entitlement and can vary by bucket/region. | Medium–High |
| 5. Business data/API/admin | Move domain logic and admin operations one bounded domain at a time. Preferred lower-risk option: retain Django temporarily on Cloud Run + Cloud SQL and progressively port admin/API behavior. If Firestore is selected as canonical, first prove query/index/transaction/report compatibility and build a replacement admin on Cloud Run; avoid client writes to privileged records. | Firestore free quota on Spark is bounded; Cloud Run for server-side logic and Cloud SQL are billing-gated. Firestore quotas may stop service at Spark limits; no automatic Blaze upgrade should be assumed. | Very High |
| 6. Notifications/jobs/analytics | Preserve FCM delivery, preference enforcement, history/read state, idempotency and audit; replace synchronous sends with an outbox/Cloud Tasks/Cloud Run worker only after tests. Add Cloud Scheduler only for an identified scheduled workflow. Separate product analytics from security/audit history. | FCM no-cost, quotas apply. Cloud Tasks/Scheduler have limited free usage but GCP billing setup and downstream Cloud Run/networking costs must be planned. | High |
| 7. Controlled production cutover | Feature-flag/read-only shadow comparison, staged cohorts, freeze/write strategy, repeatable delta sync, owner go/no-go, rollback window, support/on-call and measured SLOs. Cutover only after explicit approval and backups. No destructive legacy cleanup until retention/legal and rollback windows expire. | Cloud spend approval and alerts required; alerts are not hard caps. | Very High |
| 8. Decommission (separate approval) | Only after proven reconciliation, retention, legal holds, audit export, rollback expiration, and owner sign-off; then separately plan legacy service shutdown. | Explicit owner authorization. | High |

### Phase 1: Spark-compatible first implementation

The first implementation **after approval** should be a non-production Firebase Auth/account-link pilot for existing Django accounts:

1. Confirm Firebase Console Email/Password provider and reviewed email templates for `ven-app-eefd2` (owner reports already done; independently unverified).
2. Add the compatible official FlutterFire Auth package and mockable service boundary; do not add registration that silently creates a separate account.
3. Keep the legacy Django login available. An existing user signs into Django, then enrolls/signs in a Firebase identity for the same verified email. Call the existing authenticated Django link endpoint with a Firebase ID token; Django remains the source of user ID, role, permissions, and data.
4. Handle conflicts (unverified email, mismatch, UID already linked, Firebase email already owned) as a recoverable support flow; never auto-link by unverified client claims or auto-create a duplicate Django record.
5. Test Auth and UI flows with official Firebase Auth emulator or mocks before live project use; classify tests accurately.
6. Only after stability, add App Check in monitor mode and then enforce after legitimate-device telemetry. Add Analytics/Crashlytics only with consent/privacy review. Keep Remote Config values non-sensitive and never use them as authorization.

Registration/password policy requires a separate identity decision. Current Django registration creates a subscriber and DRF token; creating Firebase identities before/after that request can create split accounts. Define compensating/retry behavior before changing signup.

## Spark and billing gates

- **Spark-eligible in principle:** Firebase Auth non-phone methods, FCM, Analytics, Crashlytics, App Check, Remote Config, Firebase Hosting static delivery, and Cloud Firestore within its Spark free quotas.
- **Not Spark-compatible:** Firebase Storage (required Blaze for access/provisioning as of 2026-02-03); Cloud Functions deployments; Cloud Run production compute and Cloud SQL/other metered Google Cloud products; Firebase App Hosting. Exact eligibility depends on the specific product, feature and project.
- Firebase does not automatically upgrade Spark to Blaze because a quota is exceeded. Spark products may stop accepting use, disable service, or require waiting for a quota reset; verify product-specific behavior.
- Do not connect billing or upgrade without explicit owner approval. If approved later, set budgets, alerts, product-level usage monitoring, quotas, and documented disable/incident procedures first. Budget alerts are notifications, not guaranteed maximum spend. Some product/service-specific spend caps exist, but must not be assumed to cover all charges.

## Principal risks/dependencies

1. **Identity collisions and lockout:** Existing Django accounts may not have Firebase identities/passwords. Email equality alone is not proof; preserve Django-authenticated linking, verified-email requirement and server revocation checks.
2. **Privilege escalation:** Firebase UID is not a role. Never allow the client to set `role`, staff/superuser, claims, moderation status or target audience. Server issues claims only from audited canonical role records.
3. **Relational-to-document mismatch:** Many-to-many/self-referential/unique/aggregate relationships and Django admin bulk operations do not translate mechanically to Firestore. Cloud SQL on Google Cloud is a viable lower-risk interim/end state.
4. **Media and plan:** Current local `MEDIA_ROOT` cannot be replaced with Firebase Storage on Spark. Enabling Storage or preserving an existing Firebase bucket needs Blaze from 2026-02-03.
5. **Admin parity:** A custom Firebase-backed admin requires comprehensive server-side permission checks, audit, moderation, role workflows and break-glass access; existing Django Admin is not replaced by Firebase Console.
6. **Billing/cost control:** Free-tier caps, geography, egress, storage operations, indexes, backups/PITR, App Check attestation, Cloud Run, SQL, builds, logs, tasks and secrets all affect costs. Free allowances are not a spending ceiling.
7. **Availability/rollback:** App Check enforcement, auth/provider config, Firestore rules, storage rules, token/session cutover, FCM device migration, and DNS/client release timing can lock out clients or strand data.
8. **Privacy/compliance:** Analytics/Crashlytics, email recovery, user data location/retention, children/consent, and audit data need policy and legal review.
9. **Business workflows:** FCM and Django signal/admin send behavior is synchronous today. Moving to asynchronous queues changes delivery timing and requires idempotency, retries, dead-letter handling, and user-visible history preservation.

## Next-step recommendation and approval boundary

The safest next step is **a read-only owner architecture gate**, not resource creation or production migration: confirm the non-secret facts (Spark status, Email/Password enabled, reviewed templates), choose whether to retain Django on Cloud Run + Cloud SQL or fund a Firestore/domain/admin rewrite, confirm security and cost owners, and approve a non-production Firebase Auth pilot. Do not share service-account JSON or tokens. No implementation is authorized by this assessment; wait for explicit owner approval after reviewing these reports.

## Official sources (accessed 2026-11-01)

- [Firebase pricing plans](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans)
- [Firebase product pricing](https://firebase.google.com/pricing)
- [Firebase Auth Flutter setup](https://firebase.google.com/docs/auth/flutter/start)
- [Firebase Auth limits](https://firebase.google.com/docs/auth/limits)
- [Cloud Firestore free quota and pricing](https://firebase.google.com/docs/firestore/pricing)
- [Cloud Storage plan change FAQ (effective 2026-02-03)](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)
- [Firebase Hosting quotas and pricing](https://firebase.google.com/docs/hosting/usage-quotas-pricing)
- [Cloud Functions quotas](https://firebase.google.com/docs/functions/quotas)
- [Cloud Run pricing](https://cloud.google.com/run/pricing)
- [Cloud SQL pricing](https://cloud.google.com/sql/pricing)
- [Budget and surprise-bill controls](https://firebase.google.com/docs/projects/billing/avoid-surprise-bills)
- [Firebase App Check](https://firebase.google.com/docs/app-check)
- [Firestore Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [Cloud Storage Security Rules](https://firebase.google.com/docs/storage/security)
- [Firebase Remote Config](https://firebase.google.com/docs/remote-config)
- [Firebase Analytics](https://firebase.google.com/docs/analytics)
- [Firebase Crashlytics](https://firebase.google.com/docs/crashlytics)
- [FCM throttling and quotas](https://firebase.google.com/docs/cloud-messaging/throttling-and-quotas)
