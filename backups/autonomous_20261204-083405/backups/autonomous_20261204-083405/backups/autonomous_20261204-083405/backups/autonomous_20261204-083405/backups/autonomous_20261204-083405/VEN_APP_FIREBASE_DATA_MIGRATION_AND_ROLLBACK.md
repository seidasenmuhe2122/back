# VEN APP Firebase / Google Cloud Data Migration and Rollback

**Assessment date:** 2026-11-04
**Mode:** Local tooling and emulator validation. No production database export, production account creation, Firebase deployment, production migration, or destructive operation was performed.

## Non-negotiable invariants

- Django remains current system of record until a separately approved cutover.
- Preserve Django primary keys as immutable `legacy_id` values and maintain explicit crosswalks. Do not derive identity by email alone.
- Preserve FKs, many-to-many links, status histories, timestamps/timezones, nullable values, ordering, unique constraints, audit records, ownership, role assignments, notification receipts/delivery outcomes, and file relationships.
- No writes from clients to privileged roles, editorial status, campaign targets, audit, system settings, counters, billing configuration or user identifiers.
- Never copy service-account credentials, raw auth tokens, passwords or FCM tokens into reports, logs, unsecured exports or application bundle.
- Treat all migration exports as sensitive; encrypt at rest/in transit, scope access, expire temporary copies, and log access.
- Every phase has a tested inverse/rollback or a declared point of no return. No destructive legacy deletion until owner approval, retention/legal review and rollback expiry.

## Migration inventory and records

Models and current relationships: `CustomUser`/role/permissions and DRF auth records; `AdSenseReport`; `Category` self-parent; `Tag`; `Article` to category/author and M2M tags; `ArticleGallery`; `AnalyticsEvent` to article/category/user; singleton `SystemSetting`; `Feedback`; `AuditLog`; `Comment` to article/user/self-parent; `ArticleLike` and `ArticleBookmark` unique user/article; `UserReport` to reporter/article/comment; `DashboardWidgetConfig`; `NewsletterSubscriber`; `NewsletterBroadcast`; `PushNotification` with target user and article identifier; one-to-one `NotificationPreference`; unique user/topic `NotificationTopicSubscription`; unique-token `PushDevice`; unique user/notification `NotificationReceipt`; unique notification/device `PushDelivery`; plus Django auth groups, permissions, sessions, admin logs, and DRF tokens.

File records are `Article.cover_image`, gallery images and `SystemSetting.logo`, with both stored file references and optional external `image_url`/video URL. Existing production object storage/bucket is **UNVERIFIED**; local settings use filesystem storage. User-generated media volume, file hashes, legal retention and orphan files must be inventoried.

The repo also contains `firebase.json` referencing `firestore.rules` and `storage.rules`. Checked-in Firestore rules restrict most writes and Storage rules deny all access; deployed rule status and project data are **UNVERIFIED**. Rules must be reviewed and emulator-tested against the final schema before any import or client traffic.

## Local migration tooling status

The read-only exporter at `ops/data/export_django_to_json.py` now snapshots categories, tags and articles while preserving IDs and relationships, derives bounded search tokens, checks duplicate/missing relationships and validates image URL shape. `--dry-run` prints counts and validation without writing files. `--check-images` additionally checks referenced legacy objects through Django's configured storage backend; this performs reads only. Export files can contain article content and must be kept in approved, access-controlled storage.

The new `ops/data/import_json_to_firebase.py` defaults to validation only. It maps the snapshot to `categories`, `tags` and `news`, preserves legacy author/media references, rejects unsafe or incomplete mappings, refuses to overwrite different existing documents, skips exact matches on retry, and uses create-only batches so a partial run can resume. Writes require both `--project ven-app-eefd2` and `--confirm-project ven-app-eefd2`. **Do not use `--apply` until the owner reviews the dry-run report and separately confirms the production import.** Neither tool has been run against the PostgreSQL database or production Firebase.

Coverage is deliberately limited to categories, tags and articles. User accounts, permissions, galleries, comments, analytics, notification history/devices/preferences, feedback and other Django models are not migrated by these scripts. Media bytes are not copied to Firebase Storage; the exporter records legacy paths and validates them only when `--check-images` is explicitly used.

## Phased migration runbook

### Phase 0 — Inventory and baseline (read-only)

1. Owner confirms source of truth, production database/host, Firebase project resources and bucket state, record counts, file storage, role/admin roster, DNS, service dependencies and retention policy.
2. Record code/schema commit, DB schema/migration revision, row counts per model, null/unique distributions, FK orphan counts, file inventory/size/checksum, role counts and FCM/device/receipt counts. Use sanitized counts only in planning documents.
3. Define region, availability, RPO/RTO, latency, cost ceilings and target architecture; decide Cloud SQL bridge versus full Firestore rewrite.
4. Obtain owner approval for backups and staging exports; current phase does not make them.

### Phase 1 — Non-production identity bridge

1. Use Firebase Auth only for test identities and a non-production Firebase project/emulator. Keep existing Django IDs and passwords in Django; do not import hashes or make duplicate accounts.
2. Existing users first authenticate to Django. Then Firebase Auth creates/authenticates a Firebase identity using the same email, requires verified email, and sends ID token to the existing `/api/firebase/link/` endpoint.
3. Server maps UID to existing account atomically, rejects mismatches/conflicts, preserves legacy ID/roles. Record a minimal crosswalk `{firebase_uid, legacy_user_id, linked_at, method, status}` in the authoritative DB; no client-supplied target identity.
4. Test expired/revoked/invalid token, wrong project, unverified email, email mismatch, duplicate UID, already linked and interrupted network; no auto-link/relink. Existing Django regression tests are mocked and do not satisfy live test gate.

### Phase 2 — Backups and rehearsal in Google Cloud staging

1. After explicit billing/security approval, create encrypted database backup and immutable copy/export of media; verify restoration in isolated environment before staging import.
2. Provision non-production Cloud Run/Cloud SQL or selected Firestore target and Secret Manager through reviewed IaC, distinct project/service identities; no production resources.
3. Run repeatable, idempotent ETL with a migration ledger, deterministic ID map, batch checkpoints and source/target counts. Do not run live dual-write to two canonical databases without an outbox and consistency design.
4. Rehearse restore, delta sync, write freeze, rollback and old-client compatibility, including failure midway through each batch.

### Phase 3 — Data-specific transformations

#### Accounts and authorization

- Export stable Django user PK, username/email normalization, active/staff/superuser/role, groups, explicit permissions, creation dates, `firebase_uid`, and related record counts. Exclude password hashes from routine migration exports.
- Do not assume Django password hashes can be imported into Firebase Auth. Require official supported hash/parameter compatibility and a security review before a specialized bulk import. Safer default is verified enrollment/password reset or staged just-in-time linking with user-controlled recovery; never email passwords.
- Map existing Firebase UID only where already validated; enforce one-to-one UID/user mapping and normalize emails for conflict reports without collapsing distinct accounts.
- Never elevate Firebase claims from client request. Server maps canonical roles; import existing roles/permissions and test each user/permission.
- DRF token hashes/legacy tokens/sessions must not be copied as Firebase sessions. Define overlap period, forced reauthentication, revoke/rotate behavior and compromised-session response.

#### Profiles and records

- Keep all Django PKs in `legacy_id`; build crosswalks for each collection/table. Import parents before child records or use staged reference resolution.
- Category parent tree must be acyclic; tag names/slugs unique; article category/author and gallery/tag references validated. Preserve published/draft/review/archived status and publication times.
- Preserve comments/reports moderation and author IDs. Preserve unique like/bookmark pairs; use deterministic IDs such as `{userId}_{articleId}` only after collision tests.
- Preserve settings singleton as one validated public configuration plus separate privileged secret/admin data. Do not move API keys or secrets into Remote Config/Firestore.
- Analytics event data can be large and privacy-sensitive; define retention/aggregation and whether to migrate raw events, rollups or neither before ETL.
- Store exact decimal financial/ad report amounts using decimal-compatible representation and reconcile sums; do not approximate with floating point.

#### Files

- Firebase Storage cannot be used on Spark: current official docs require Blaze for bucket creation/access from 2026-02-03. This is a hard owner-approved billing gate.
- Preserve bytes; copy to deterministic object path with source reference, MIME, size, hash, visibility, owner, article/gallery relation and timestamps. Recompute target checksum and compare; never use public read as a migration shortcut.
- Maintain old media read path while new uploads go to one defined source. For each file verify target object exists, size/checksum matches, metadata is safe, and target DB points to it; track missing, duplicate, corrupt and unreferenced objects.
- Retain source media until cutover and rollback window end. Avoid deleting original objects during copy; handle external URLs separately and do not ingest them without licensing/security review.

#### Notifications

- Preserve notification text/target, actor/sender, created/sent state, per-device delivery attempts, provider message IDs/errors, preference flags, topics and per-user read receipts.
- FCM registration tokens are device capabilities: encrypt/restrict access, migrate only current valid token records when justified, prevent cross-user takeover and do not include token values in logs/artifacts.
- Firebase UID mapping changes must not break owner-scoped notification receipts. Reconcile one receipt per canonical user/notification and unique delivery per notification/device.
- FCM transport is not history. Preserve history in canonical records and maintain existing preference/recipient selection rules server-side. No bulk push should be sent during ETL.

### Phase 4 — Reconciliation and shadow reads

For each import batch compare:

- Source/target row/document counts by model, status, date range and role; zero unresolved primary-key collisions, missing parents, invalid FKs and unexplained orphan files.
- Canonicalized content hashes for article title/body/summary, category/tag links, policy settings and media; allow only documented sanitizer/normalization changes.
- User crosswalk one-to-one properties, verified-email claims, role/permission matrix and relationships; sample owner review for all privileged accounts.
- Unique constraints, decimal sums, notification receipt/read states, push delivery counts, and dashboard metric fixtures.
- Query/API response parity on redacted fixtures, search/pagination/order, public/private visibility and admin actions.
- Shadow reads compare old/new with no new-system writes to production; alert on mismatch and do not change user-visible source until owner signs off.

Threshold to proceed: zero unauthorized visibility/privilege differences, zero unexplained account/content/file/notification data loss, and all defined counts/checksums/contracts reconciled. Exceptions require explicit owner risk acceptance and documented disposition; never silently skip.

### Phase 5 — Cutover and rollback

1. Publish rollback owner, incident roles, support plan, client version coverage, DNS/routing/feature flags, freeze window, RPO/RTO and stop conditions.
2. Back up source immediately before cutover; verify backup restore. Freeze or serialize writes; run final delta ETL; reconcile before switching reads/writes.
3. Route a small, reversible cohort or read-only traffic first. Keep target writes authoritative only after consistency model is operational; avoid uncontrolled dual writes. For each write use transactional outbox/idempotency and replay ledger if two systems must be synchronized.
4. Monitor auth/link failures, 401/403/409, API latency, 5xx, read/write rates, cost/quotas, media failures, notification delivery/read history, admin actions and role-denial metrics. Maintain rapid route-back.
5. Rollback immediately if data/privilege mismatch, account lockout, elevated errors, cost threshold/abuse, missing media, loss of admin/audit, or owner-defined SLO breach. Route clients/backend back to previous service and replay only an audited delta if safe.
6. After rollback or partial failure: stop migration workers, preserve checkpoint/ledger/logs, disable target writes without deleting target data, repair/reconcile offline, and seek owner approval before retry.
7. Keep original DB/media read-only and backups available through approved rollback/retention window. Decommission only under separate explicit approval.

## Rollback matrix

| Migration step | Rollback method | Data safety condition |
|---|---|---|
| Firebase Auth enrollment/link | Keep Django DRF login active; do not unlink a validated UID automatically. Disable new enrollment through client release/flag; preserve crosswalk for support. | Any UID removal requires audited account recovery and proof of ownership; no bulk relink. |
| API reads move to Firestore projection | Route reads to previous API/SQL; stop projection jobs; preserve source writes. | Projection is disposable/rebuildable from source; never authoritative during shadow phase. |
| Django/API moves Render preview to Cloud Run preview | Route preview traffic back; preserve both environments without production data. | Same migration schema, secrets rotated separately; no production DNS/DB change. |
| Production DB to Cloud SQL | Route traffic to old canonical DB only if old DB captured all accepted writes; otherwise replay a verified outbox/delta. | Strict write freeze/ledger and point-in-time backup before swap; no simultaneous independent writes. |
| Media to Cloud Storage | Restore old URLs/paths or origin proxy; keep original source objects; re-point DB paths. | Keep old objects and target hashes; only delete on separately authorized cleanup. |
| Firestore full cutover | Route back only if old source captured all writes or delta replay is lossless. | No rollback if untracked target-only writes occurred; stop/go gate must prevent such a state. |
| FCM/admin task replacement | Disable new worker, keep old sender available, drain/reconcile outbox and delivery states. | Idempotency keys prevent duplicate sends; never resend an ambiguous batch without delivery lookup. |

## Status and blockers

- Existing Django models/records and account-link endpoint: **IMPLEMENTED** in inspected repository; production data state beyond repository is **UNVERIFIED**.
- Firebase Auth linking bridge: **IMPLEMENTED_NOT_VERIFIED** server code/tests; Flutter client linking not present at time of assessment.
- Firebase Storage production use: **BLOCKED / UNVERIFIED** pending owner verification that Blaze billing is linked and the production bucket/configuration is ready.
- Local Firestore/Storage rules: **IMPLEMENTED and emulator-tested**; deployed rules/indexes, production bucket and production data are **UNVERIFIED**.
- Data migration tooling for categories/tags/articles: **IMPLEMENTED and unit-tested**; production export/import, backups, media transfer, remaining-model migration and cutover are **NOT PERFORMED**.

## Official references (accessed 2026-11-01)

- [Firebase Storage billing-change FAQ](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)
- [Firebase Auth and account linking](https://firebase.google.com/docs/auth/flutter/account-linking)
- [Firebase Admin import users](https://firebase.google.com/docs/auth/admin/import-users)
- [Verify Firebase ID tokens](https://firebase.google.com/docs/auth/admin/verify-id-tokens)
- [Firestore pricing/free quotas](https://firebase.google.com/docs/firestore/pricing)
- [Firestore data model](https://firebase.google.com/docs/firestore/data-model)
- [Firebase Emulator Suite](https://firebase.google.com/docs/emulator-suite)
- [Firestore backup/PITR](https://firebase.google.com/docs/firestore/backups)
- [Google Cloud SQL backups](https://cloud.google.com/sql/docs/postgres/backup-recovery/backups)
- [Cloud Storage pricing](https://cloud.google.com/storage/pricing)
- [Firebase budget alerts and spend caps](https://firebase.google.com/docs/projects/billing/avoid-surprise-bills)
