# VEN APP Django-to-Firebase / Google Cloud Mapping

**Assessment date:** 2026-11-01
**Status:** Assessment only; no source, service, or data changes made.

The proposed end-state uses Firebase Auth for identity, Firestore only where the document/query model fits, Cloud Storage for files after a billing gate, FCM for push, and a trusted Cloud Run service for privileged domain operations. Cloud SQL for PostgreSQL is the recommended compatibility bridge and may remain the long-term canonical store if transactional relational workflows and Django admin parity outweigh a Firestore rewrite. This mapping does not endorse unrestricted Flutter-to-Firestore writes.

**Status convention:** The current Django models/routes/admin behavior listed below are **IMPLEMENTED** in the inspected repository; the live production record counts and deployed configurations are **UNVERIFIED**. All proposed Firebase/Google Cloud mappings in this report are **NOT_IMPLEMENTED** unless a specific current implementation is stated. The checked-in Firebase rules/config files exist, but deployment/validation is **IMPLEMENTED_NOT_VERIFIED**.

## Data model mapping

| Existing Django model / records | Proposed Google Cloud representation | Migration and authorization notes |
|---|---|---|
| `CustomUser`, `firebase_uid`, Django auth user/password, DRF `Token`, Groups, `Permission`, session rows | Firebase Auth UID is login identity. Minimal `/users/{uid}` profile or Cloud SQL profile keyed by stable legacy Django PK; legacy ID retained as immutable migration reference. Server role/permission tables remain canonical until authorization parity is proven. | Do not trust client profile fields for role. No direct password-hash import assumed. Link Firebase UID only through authenticated account and verified email; preserve user PK and existing relationships. Firebase refresh token is managed by SDK; server API verifies ID tokens. |
| `AdSenseReport` | Cloud SQL table during admin/report parity; optional BigQuery reporting projection later. | Decimal earnings/date precision and historical records need reconciliation; do not treat analytics as authoritative financial ledger. |
| `Category` (self-parent, active, slugs) | Firestore `/categories/{stableId}` with `parentId`, or Cloud SQL during parity. | Enforce unique slug and valid parent/cycle constraints in trusted server; document rules alone are not relational constraints. |
| `Tag` | `/tags/{stableId}` or Cloud SQL; article tag references as stable IDs. | Enforce unique normalized slug/name server-side and preserve M2M associations. |
| `Article` | `/articles/{stableId}` with category/author/tag IDs and editorial/publication fields; Cloud SQL recommended during migration for joins, ordering, uniqueness, and admin reports. | Only published content readable publicly. Draft/under-review/archived visibility and author ownership are server enforced. Sanitize rich text server-side. Counter updates require atomic server logic; do not accept client-set view totals. |
| `ArticleGallery` | Subcollection `/articles/{id}/gallery/{galleryId}` metadata; binary in Cloud Storage. | Preserve ordering, captions and original object path; use server-validated metadata and checksum. |
| `AnalyticsEvent` | Aggregate product events in Firebase Analytics; business/audit/report events in controlled Cloud SQL/Firestore event ledger, or BigQuery only after data-governance decision. | Firebase Analytics does not replace queryable authoritative event history. Minimize PII and retain needed event dimensions. |
| `SystemSetting` singleton (content, policy, app version, ads/placements/campaigns, UI content) | Public non-sensitive runtime flags in Remote Config with safe defaults; editorial policy/copy, logo metadata, app catalog and server settings in `/publicConfig/{key}` or Cloud SQL. | Remote Config is not a secret store or authZ service. Only allowlisted fields public; financial/ad/admin values require server ACL and avoid pushing private targeting data to clients. |
| `Feedback` | `/feedback/{id}` with server-controlled creation and status/admin fields; or Cloud SQL. | User can submit own sanitized message only; restrict reads/admin changes to trusted backend. Rate limit and retention. |
| `AuditLog` | Append-only Cloud SQL or server-written Firestore audit collection; optional export to Cloud Logging/BigQuery. | Never allow client writes/updates/deletes. Record actor, target, before/after delta, time and correlation ID; restrict access and protect retention. |
| `Comment` (article/user/parent, moderation status) | `/articles/{id}/comments/{id}` or normalized collection plus parent IDs; server writes/moderation. | Author can submit own pending comment; only moderator server can approve/spam/delete. Validate parent is same article; prevent forged user/status. |
| `ArticleLike`, `ArticleBookmark` | Per-user subcollections `/users/{uid}/likes/{articleId}` and `/users/{uid}/bookmarks/{articleId}` or Cloud SQL join tables. | Idempotent unique key; derive UID from verified auth; protect counts from client tampering. Existing Flutter bookmarks are local preferences, distinct from these server models. |
| `UserReport` | Server-created `/reports/{id}` or Cloud SQL. | Submitter identity derived from token; moderation state/resolution only on trusted server. Protect reporter data. |
| `DashboardWidgetConfig` | Admin-only `/adminConfig/dashboardWidgets/{widgetId}` or Cloud SQL. | Never accept caller-provided metric values as canonical; compute metrics server-side. |
| `NewsletterSubscriber` | Dedicated consent/subscription records in Cloud SQL or Firestore; subscription/unsubscribe endpoints on Cloud Run. | Verify email ownership/consent and one-click unsubscribe; do not expose subscriber list to client. Email delivery provider not found in current repo and is a separate design/cost/legal gate. |
| `NewsletterBroadcast` | Admin-only Cloud SQL/Firestore record plus Cloud Tasks queue/outbox for delivery. | Server validates recipients and idempotency; delivery state distinguishes queued/sent/failed. Existing action only marks as sent; no actual email sender identified. |
| `PushNotification` | Server-owned notification/campaign document; Cloud SQL bridge may preserve existing workflow. | Target type all/topic/article/user is highly privileged. Only admin API can create/send; recipient targeting computed server-side, never from client claims. |
| `NotificationPreference` | `/users/{uid}/notificationPreferences/{...}` or user profile subdocument. | User may update only own allowlisted boolean fields/topics; enforce user consent and server-side eligibility. |
| `NotificationTopicSubscription` | User-topic subcollection or server-owned membership table. | Validate topic allowlist and derive UID server-side; never trust a request to broadcast to arbitrary topic. |
| `PushDevice` | Server-managed `/users/{uid}/devices/{deviceId}` token record or Cloud SQL. | FCM token is sensitive capability data; never expose tokens or allow cross-user reassignment without server check. Rotate/remove on sign-out and invalid token. |
| `NotificationReceipt` | `/users/{uid}/notificationReceipts/{notificationId}` or Cloud SQL. | A user may update own read marker only; no modifying notification body/recipient/sender. Maintain unique per user/message semantics. |
| `PushDelivery` | Server-only delivery subcollection/Cloud SQL record + task outbox. | Preserve per-device status, provider message ID, errors, deduplication and retry history; redact tokens from records/logs. |
| `NewsletterSubscriber` / broadcast, category/tag/article galleries and all FK/M2M relations | Firestore normalized document references plus Cloud Run transactions or Cloud SQL. | Firestore has no relational joins or general unique constraints; define stable IDs, indexes, cascade/soft-delete behavior and consistency invariants before importing. |
| Django `ContentType`, `Group`, `Permission`, admin log/session/authtoken internals | Server-side authorization/role tables and audit system in Cloud SQL or server-managed Firestore; Firebase Auth custom claims may be a bounded cache of server-issued role labels. | Do not copy Django built-in permission codenames blindly into client rules. Claims are stale until refresh and must not replace server-side enforcement for high-impact writes. |

## Django endpoint and page mapping

All current API URLs are under `/api/`:

| Current API route | Proposed replacement | Key server-side behavior |
|---|---|---|
| `POST /api/login/`, `/api/register/`, `/api/logout/`, `GET /api/me/` | Firebase Auth client for credentials + Cloud Run API validating Firebase ID tokens; staged legacy DRF fallback then explicit retirement. | Preserve user IDs/roles; map verified UID to canonical record. Revoke/delete old DRF token under explicit session strategy. Avoid duplicate Firebase/Django accounts. |
| `POST /api/firebase/link/` | Keep as compatibility bridge, later move to Cloud Run identity-link handler. | Existing server verification checks revoked token, verified email, exact user email match and UID conflict. Keep atomic uniqueness and authenticated legacy-account context. |
| `/api/articles/` list/detail/create/update/delete; `/api/categories/`; `/api/tags/` | Public published reads may use Firestore projection; author/editor writes and state transitions through Cloud Run. | Preserve search/category filtering, role scopes, author review constraints, publication state and atomic view analytics. |
| `/api/settings/` read-only catalog | Remote Config for flags; public configuration service/Firestore for editorial copy/catalog; admin updates via server. | Preserve public/staff field separation; never expose ad/network campaign admin metadata unintentionally. |
| `/api/audit-logs/` | Authenticated admin Cloud Run endpoint over append-only audit store. | Same manager-only visibility; immutable and least privilege. |
| `/api/feedback/` | Callable HTTPS Cloud Run API or constrained Firestore create rule. Prefer server for sanitization/rate limiting. | Throttling, validation, safe content and admin review. |
| `/api/notifications/devices/`, `/preferences/`, `/history/`, `/<id>/read/`, `/article-notification-status/<articleId>/` | Cloud Run notification API and per-user receipt/preferences; FCM remains transport. | Enforce current user ownership, preference filtering, history pagination and idempotent read updates. |
| `/api/dashboard-stats/`, `/dashboard-metrics/`, `/dashboard/widgets/`, `/analytics-dashboard/`, `/admin/analytics/` | Cloud Run server-computed dashboard/report endpoints backed by SQL or maintained aggregates/BigQuery. | Never let client author metric values; preserve hourly/daily/weekly/monthly/all ranges and admin authorization. |
| DRF router `/api/settings/`, `/audit-logs/`, `/articles/`, `/categories/`, `/tags/` | Server/API route implementations with parity; do not assume Firestore direct query reproduces DRF serializers/pagination/search. | Tests must lock method-level access, serialization, filters, ordering and pagination. |
| Public `/`, `/home/`, `/article/<slug>/`, `healthz/` | Static frontend/Firebase Hosting where practical; Cloud Run SSR/API for dynamic pages and health checks. | Preserve SEO metadata, search, featured/latest/trending, category navigation and server security headers. |

`firebase.json` points to checked-in `firestore.rules` and `storage.rules`. The current Firestore rules default-deny unmatched paths and all writes except a constrained notification-preference write/read-marker update; current Storage rules deny all access. These checked-in files are not proof that rules are deployed or Emulator-tested. **IMPLEMENTED_NOT_VERIFIED**.

Other routes: Django built-in `/admin/` and custom hidden admin path; static/media routes depend on environment. The admin path is dynamically configured and must not be hard-coded as a security control.

## Admin and operations replacement inventory

Firebase Console is project administration, not a replacement CMS. Build and test a separate privileged operations console or temporarily retain Django Admin on Cloud Run. Every operation below must be preserved or explicitly retired:

- Users: create/edit/deactivate users, roles, explicit permissions/groups, grant/remove superuser actions, and audit role changes.
- Groups and Django permission catalog.
- Articles: create/edit/delete, author ownership, gallery inline, publication status, feature/breaking, mark published/draft/archived, and send selected article notifications.
- Categories (hierarchical) and tags (CRUD).
- Comments: approve, spam, delete; user reports: resolve/dismiss.
- Feedback: inspect/search; read-only content fields.
- System settings: singleton app/policy content, logo, maintenance, version/update, ad/network/placement/campaign configuration.
- Audit logs: read-only.
- Push campaigns: all/topic/article/user targeting, send selected, view delivery inline/status/errors and deduplicate sends.
- Newsletter subscribers: search/filter/deactivate; newsletter broadcasts: edit/mark sent. A real sending service is not present in the inspected source.
- Article gallery, likes, bookmarks, AdSense reports.
- Dashboard stats, analytics timeframes, custom widget configuration, ad metrics.
- Admin URL hardening, role gates, actor/change logging, rich-text sanitization, and operator break-glass lifecycle.

## Server-side logic that must not move to the client

Authentication token verification/account mapping; role resolution; editorial publish/review/delete decisions; article author scoping; rich text sanitization; view counters and analytics aggregation; moderation; report resolution; campaign recipient selection; notification preference enforcement; FCM sends/retries/deduplication; device-token reassignment; user/admin/audit operations; newsletter subscriber exports; dashboard metrics; configuration writes; file validation and object metadata; any operation requiring cross-record transaction, rate limit, anti-abuse, secret, or audit.

Firestore Security Rules can constrain direct user-owned operations but cannot replace privileged server logic or make Admin SDK writes subject to client rules. For highest-risk records, route writes through Cloud Run.

## API parity verification gate

Before any endpoint cutover, create contract tests for unauthenticated/authenticated/author/editor/admin users; all route methods; JSON schemas and optional fields; pagination and ordering; search/category; profile identity; every notification preference/topic/read/list edge; error status; throttling; and legacy clients. Differentially compare old/new response fixtures with sensitive data redacted.
