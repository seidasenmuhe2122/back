# VEN APP Firebase Production Architecture Report

> **Decision update (2026-11-05):** The owner has selected Firebase Spark only.
> This report's earlier Blaze-oriented target and migration status are
> historical and are superseded by
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md).
> No billing change, deployment, production data operation, or AAB build was
> performed for this update.

**Prepared:** 2026-11-01  
**Firebase project:** `ven-app-eefd2`  
**Target identity:** VEN APP — Android `com.venapp.app`, iOS `com.venapp.app`  
**Architecture status:** **Migration not complete. Existing production data and Django functionality have not been removed or migrated.**

> **Status update (2026-11-04):** This document records the earlier baseline and is not the latest implementation checklist. See [FIREBASE_PRODUCTION_IMPLEMENTATION_CHECKLIST.md](./FIREBASE_PRODUCTION_IMPLEMENTATION_CHECKLIST.md) for current repository changes, emulator results, and remaining owner actions. No production deployment or data migration has occurred.

> **Django API update (2026-11-27):** The app and `render.yaml` configure
> `https://ven-app-4g3p.onrender.com`; the earlier probes of
> `https://ven-app.onrender.com` targeted a legacy host and returned 404s.
> Read-only GET checks of the configured host found `/api/articles/` responds
> with JSON 200, `/api/v1/admin/firebase-articles/` responds with JSON 401
> without credentials, and admin Categories, Feedback, and Notifications
> respond with HTML 404s. Health and dashboard checks timed out in that probe.
> The corresponding routes are present in local Django URL configuration.
> This update does not authorize deployment or a Firebase content migration;
> Django remains the trusted backend for the requested admin workflows.

## Executive summary

This repository currently contains a Django/DRF application and Flutter mobile client. The app authenticates against Django, reads business data through Django APIs, and stores some reading preferences locally. Firebase Core, Cloud Messaging, and Django Firebase Admin notification-delivery source are present. An additive Django field and endpoint now support linking a Firebase UID after Firebase Admin verifies a revocation-checked ID token and matching verified email; the Flutter client does not yet create/sign into Firebase Auth identities. Firestore, Storage, Analytics, Crashlytics, App Check, and Remote Config are not integrated into application behavior.

This work wires the existing matching Android/iOS Firebase client configuration into the mobile targets, aligns iOS identity with the owner's explicit `com.venapp.app` requirement, adds VEN APP native branding, and adds Firebase deployment configuration with conservative Firestore/Storage security rules. The rules and cloud integrations are **not deployed or emulator-tested**. No production database, account, file, or notification history was copied or deleted.

The full Firebase-first target cannot safely be completed in this environment: active Flutter/Dart is too old for the project's SDK constraint; Firebase Console and billing configuration are unavailable; the legacy API hostname returns 404 and the configured host still lacks several admin routes; no production export is present; and a backup restore was not independently verified here. The owner selected just-in-time password-preserving linking and reports that the production database/media backup is verified. That owner confirmation is recorded but not independently verifiable in this workspace.

## Current and target architecture

### Current verified source architecture

- Flutter uses Django REST token authentication and Django HTTP endpoints for login, registration, profile, articles, settings, feedback, and notifications.
- Django `CustomUser` and the existing SQL database remain authoritative for identities, password hashes, roles, groups, permissions, and business data.
- Django Admin supplies editorial, moderation, application settings, newsletter, user, and notification-management functionality.
- Firebase Messaging client lifecycle and Firebase Admin delivery are implemented in source. Token registration/history/preferences are stored in Django. No live FCM delivery has been verified.
- Article/gallery/logo files are Django `ImageField` assets under local `MEDIA_ROOT`; there is no Firebase Storage client integration.
- Flutter reading history and bookmarks are local app data; they are not currently Firebase-synchronized.

### Target production architecture

1. Flutter authenticates with Firebase Authentication. Trusted server-side provisioning maps Firebase UIDs to preserved VEN APP profiles and role claims.
2. Firestore becomes the primary store for application profiles and business collections, with server-side validation for privileged operations.
3. Firebase Storage holds migrated article/gallery/branding assets, with access rules aligned to publication and editorial state.
4. FCM remains the push transport. Server-side code targets registered Firebase UIDs/devices and writes notification history and delivery outcomes to Firestore.
5. Analytics and Crashlytics collect only privacy-reviewed app telemetry. App Check may attest supported app requests but does not replace authorization. Remote Config is optional; do not duplicate Django-controlled settings until their ownership is migrated.
6. Trusted server-side operations use Google Cloud service identity/Application Default Credentials. Do not ship Admin credentials or service-account private keys in the app.
7. Preserve Django temporarily as a migration/compatibility service, then retire it only after data parity, auth/recovery, Admin replacement, security rules, and release acceptance pass.

The target needs a deliberate server-side runtime choice for Admin APIs and notification delivery (for example, Cloud Run or Cloud Functions). No Cloud resources, billing plan, or deployment were changed here. A Firebase-only production data path is not yet active.

## Firebase services

| Service | Repository status | Required next work |
|---|---|---|
| Firebase Core | Flutter dependency and `Firebase.initializeApp()` exist. Matching client configs are now copied into Android and iOS targets. | Resolve Flutter dependencies with a supported official SDK; build and run each platform; verify Firebase Console app registrations. |
| Cloud Messaging | Flutter lifecycle source plus Django Firebase Admin sender and Render secret-variable declaration exist. | Verify live server credentials, APNs, registration/permissions, and delivery on physical devices. Migrate device ownership, preferences, history, and delivery records to Firestore only after parity and backup. |
| Firebase Authentication | Backend UID-link endpoint and nullable unique `CustomUser.firebase_uid` field are implemented additively. The client login/registration/logout still use Django/DRF; there is no Firebase Auth Flutter SDK integration or recovery flow. | Implement client JIT linking only after successful Django login, require verified email, configure Firebase Auth, authorized domains and email templates, preserve legacy access during transition, and test recovery/role provisioning. |
| Cloud Firestore | **Not integrated.** | Create/configure the database only after owner approves a backup-backed migration; deploy reviewed indexes and rules; run Emulator Suite security tests and migration reconciliation. |
| Firebase Storage | **Not integrated.** | Configure the existing project's bucket and rules; migrate files with checksums and verified references; test authorized upload/download and access revocation. |
| Analytics | **Not integrated.** Django has server-side analytics events and dashboard aggregation. | Decide analytics purposes, consent and retention; map existing event reporting before enabling client collection. |
| Crashlytics | **Not integrated.** | Add after supported SDK builds and privacy/store declarations are reviewed; test controlled non-production crash reporting. |
| App Check | **Not integrated/enforced.** | Select and verify platform providers, register/configure them in the existing project, observe metrics before enforcement, and retain server-side authorization. |
| Remote Config | **Not integrated.** Django already exposes system settings and version data. | Use only for client rollout/UX settings that are intentionally moved from Django; never put secrets, authorization, or policy enforcement in client config. |
| Hosting | Django currently has a Render deployment declaration. | Decide and test the Google Cloud hosting/runtime migration. Keep existing service intact until production cutover and rollback validation. |

### Native identity/configuration applied

- Android application ID and namespace remain `com.venapp.app`.
- iOS Runner and RunnerTests bundle identifiers now use `com.venapp.app`, per the explicit request. This is a material iOS identity change from the previous source value `com.digitaltech.app`; confirm it matches the intended App Store Connect record and signing profile before distributing updates.
- The existing root Android and iOS client config files identify project `ven-app-eefd2` and match `com.venapp.app`; copies are wired into the Android app and iOS Runner resource bundle. Original root files were left untouched.
- Android and iOS display names, Flutter app title, and localization app-title strings now use **VEN APP**.
- Client Firebase configuration contains client-side project identifiers/API keys, not Admin private credentials. Continue to restrict API keys in Google Cloud as applicable. Never place `FIREBASE_SERVICE_ACCOUNT_JSON` or a service-account key in Flutter or source control.

## Django data and feature migration inventory

All current Django application models and their migration destinations are listed below. Existing Django data is the source to export; these destinations describe the proposed target, not a migration already performed.

| Django model / feature | Existing purpose | Proposed Firebase destination and preservation requirements |
|---|---|---|
| `accounts.CustomUser` | Username, email, password hash, active/staff/superuser state, role, groups, per-user permissions, and newly added nullable unique Firebase UID. | Firebase Auth UID plus `users/{uid}` profile and server-maintained custom claims. Preserve username/email/status and every role/group/manual permission mapping. Django password hashes cannot be imported as Firebase passwords; see migration decision below. |
| `accounts.AdSenseReport` | Dated impressions, clicks, earnings for admin reporting. | Protected reporting collection or Google Cloud reporting store; preserve decimal precision, dates, and aggregation behavior. |
| `news.Category` | Slug/name, parent hierarchy, activation, timestamps. | `categories/{id}` with stable IDs and parent reference. Preserve tree and ordering. |
| `news.Tag` | Slug/name and creation date. | `tags/{id}` plus article-tag references. Preserve uniqueness and search semantics. |
| `news.Article` | Rich text, style fields, author/category/tags, draft/review/published/archived state, featured/breaking, image/video links, counts, read time, dates. | `articles/{id}` with stable legacy ID/slug, references and all fields. Preserve sanitized content, review workflow, publication visibility, counts, and deep links. Do not permit direct untrusted client publishing. |
| `news.ArticleGallery` | Article-linked images, URLs, captions, timestamps. | Article gallery subcollection plus Storage object paths. Migrate files and verify every reference/checksum before switching reads. |
| `news.AnalyticsEvent` | View/search/share/published events and metadata linked to optional article/category/user. | Firebase Analytics for opted-in client events and/or protected analytical export for server/admin reporting. Preserve existing historical events separately; Analytics is not a transactional replacement. |
| `news.SystemSetting` | App name/logo, UI buttons, maintenance/policy text, version gates, ad network/placements/campaigns and operational settings. | Public-safe values in controlled app config/Remote Config; secrets and operational/admin values server-side in protected Firestore/config. Preserve existing admin controls and public serializer filtering. |
| `news.Feedback` | User feedback text, category, contact data, style, timestamp. | `feedback/{id}`; client creation only with validated size/schema and rate control; admin review server-side. Preserve PII access restrictions. |
| `news.AuditLog` | Admin actor/action, affected model/object, changes, IP/user agent, timestamp. | Server-only append-only audit collection. Preserve actor references and integrity; never allow clients to forge audit entries. |
| `news.Comment` | Article comments/replies, moderation status, style, author and dates. | Article comments subcollection or indexed collection; preserve moderation and reply hierarchy. Client writes must not imply approval. |
| `news.ArticleLike` | User/article unique like and creation date. | User/article relationship or per-user subcollection. Preserve uniqueness and counts. |
| `news.ArticleBookmark` | User/article unique bookmark and creation date. | User-owned bookmark subcollection. Preserve each user’s saved articles. |
| `news.UserReport` | Reporter, article/comment target, reason, moderation status/resolution. | Restricted reports collection; user create/read own, admin review/update only. Preserve original target and status. |
| `news.DashboardWidgetConfig` | Admin-defined metric/chart/donut widgets and order. | Admin-only configuration collection; preserve widget IDs, positions, types, sources, and values. |
| `news.NewsletterSubscriber` | Email subscription/active/unsubscribe timestamps. | Restricted subscriber collection; preserve consent/active state and unsubscribe history. |
| `news.PushNotification` | Announcement/article/user/topic targeting and delivery state/error/sender. | Notification/announcement collection, with server-only targeting and delivery mutation. Preserve recipient targeting, status, timestamps, and errors. |
| `news.NotificationPreference` | Per-user enable/category preferences. | `notificationPreferences/{uid}`; owner-scoped writes validated by rules/server. |
| `news.NotificationTopicSubscription` | User/topic subscription. | User-owned topic references with server validation; do not trust arbitrary privileged topic names. |
| `news.PushDevice` | FCM token, user owner, platform, active/timestamps. | Server-validated device registration keyed by UID/token hash or stable device record. Protect raw tokens and prevent cross-user reassignment without authenticated registration. |
| `news.NotificationReceipt` | User notification history and read timestamp. | User-scoped history subcollection. Server creates receipts; user may update only read state. |
| `news.PushDelivery` | Per-notification/device provider status, message ID, errors, timestamps. | Server-only delivery log. Preserve recipient-device linkage and sanitized error details. |
| `news.NewsletterBroadcast` | Admin newsletter content, sender, sent state/time. | Restricted broadcast collection and an approved delivery process. Preserve sent history and never mark undelivered content as sent. |
| Django site/API/Admin | Public home/article pages; APIs for articles, categories, tags, settings, auth, profile, feedback, notifications, analytics/dashboard; Django Admin workflows. | Rebuild equivalent client/API and authorized admin experience before turning off any route. Maintain URLs/deep links and feature parity through staged cutover. |
| Flutter local bookmarks/reading history/preferences | Offline/local state, not Django data. | Keep current offline behavior; any cross-device sync needs a separate opt-in migration and conflict/merge policy. Do not discard local data on account migration. |
| Django media (`MEDIA_ROOT`) | Article covers/gallery and branding images. | Firebase Storage, preserving object metadata and URLs. Copy and checksum before changing any database reference. |

### Account migration and recovery

The existing user password values are Django password hashes, not plaintext passwords or Firebase password hashes. There is no safe direct conversion. The owner selected **just-in-time linking after successful legacy login**, preserving the password the user supplied by using it in a Firebase Auth flow once the client is implemented. Firebase UID linking requires a Firebase ID token with a verified email matching the existing Django account. The backend link endpoint is implemented and tested; the Flutter Firebase Auth flow, provider configuration, and recovery flow are not yet implemented. Accounts without usable verified emails, duplicate emails, inactive/locked users, superadmins, staff, groups, and manually assigned permissions need explicit handling.

The owner reports a verified production database/media backup. It was not independently inspected or restored in this environment. Do not delete or disable a Django user, DRF token, database, or password until the corresponding Firebase identity/profile/roles and recovery path are verified and the backup is independently shown to be restorable. Firebase password recovery additionally requires owner-controlled provider/domain/email-template configuration and delivery tests.

## Security rules added

`firebase.json` points to `firestore.rules` and `storage.rules`.

- Firestore public reads are limited to article documents with `status == "published"`, plus category and tag documents.
- Draft access uses the `authorUid` field and `author` custom claim; content-admin reads use `superadmin`/`editor` role claims.
- User profile reads are owner/admin only. Profile writes and all article/category/tag mutations are denied from clients; privileged writes must go through trusted server code.
- A user may access their own notification preferences with only the three boolean preference keys. History is owner-readable; client updates are limited to setting `readAt` to server request time. Clients cannot create/delete history.
- Unmatched Firestore paths are denied.
- Firebase Storage client reads and writes are denied until the file/document ownership and publication model is implemented and tested. Trusted Admin SDK operations bypass client Security Rules; they must still enforce authorization in server code.
- Role custom claims are **not currently provisioned** by the app/backend. Until trusted provisioning exists, role-dependent rule branches deny access. Do not deploy rules as proof of production authorization.
- The current Flutter app still calls Django, so these rules do not yet replace Django API authorization.

Rules are intentionally fail-closed during the migration. They are not a complete operational ruleset for the target application and do not yet support Firebase client uploads/downloads.

## Spark, Blaze, and cost controls

- No Firebase plan change, billing account, paid service, or new Firebase resource was enabled or provisioned as part of this work.
- No automatic Spark-to-Blaze transition is configured or assumed. A billing-plan change must be an explicit owner action in the existing Firebase/Google Cloud project.
- Firebase's current official pricing, Spark quotas, plan eligibility, and per-service restrictions could not be verified during this run: the official pricing/docs endpoints failed to load, and the Firebase Console is not available in this workspace. This report intentionally gives **no quota values or unsupported free/paid guarantees**.
- Before enabling Firestore, Storage, Functions/Run, Analytics exports, or other services, review current official product pricing/limits and the project's plan. On Blaze, usage beyond applicable no-cost allowances can incur charges; exact costs depend on service, region, operations, data transfer, and storage. Availability and behavior may be restricted by product/platform or Google service/payment status. No uninterrupted-service guarantee is made.
- Billing budgets and alert channels require owner-controlled billing configuration. No budget or alert can be configured from repository source. After the owner explicitly enables billing, create project-scoped budgets with owner-selected thresholds/notification recipients and review actual usage regularly. Budget alerts notify; do not treat them as a hard spend cap or automatic service shutdown.
- No artificial application quota was introduced to suppress legitimate traffic. Apply abuse/security controls separately, and do not promise service continuity when Google suspends a product or payment fails.

Official references for owner verification (current contents were not retrieved during this run):

- [Firebase pricing](https://firebase.google.com/pricing)
- [Firebase pricing plans](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans)
- [Cloud Firestore pricing](https://firebase.google.com/docs/firestore/pricing)
- [Firebase Storage pricing](https://firebase.google.com/pricing)
- [Firebase Authentication limits](https://firebase.google.com/docs/auth/limits)
- [Firebase App Check providers](https://firebase.google.com/docs/app-check/flutter/default-providers)
- [Google Cloud budgets and alerts](https://cloud.google.com/billing/docs/how-to/budgets)

## Production configuration and owner actions

1. Confirm the iOS bundle change `com.digitaltech.app` → `com.venapp.app` matches the existing App Store Connect app and Apple provisioning profiles. The requested identifier is configured in source but no iOS build/signing verification is available on Windows.
2. Verify the existing Firebase project contains Android and iOS registrations for `com.venapp.app`, FCM is enabled, and iOS APNs credentials/capabilities are valid.
3. Configure the approved Firebase Admin service identity securely in the eventual Google Cloud runtime using service identity/ADC. Current `render.yaml` declares `FIREBASE_PROJECT_ID` and a Render secret name, but the live secret is unverified. Never expose or paste its value.
4. The configured API host is `https://ven-app-4g3p.onrender.com` in both `render.yaml` and Flutter configuration. The legacy `https://ven-app.onrender.com` host returns 404. On the configured host, read-only unauthenticated checks still found 404 HTML for admin Categories, Feedback, and Notifications. Confirm and deploy the local Django revision only with separate explicit approval.
5. Implement the selected just-in-time client linking flow. The owner reports a verified backup; independently restore-test and export SQL data/media before any authoritative cutover.
6. Decide which editor/admin workflows stay on a temporary Django bridge and who will build/operate the replacement admin UI.
7. Before enabling paid billing, explicitly approve the billing account/plan and set owner-selected budget alert thresholds and recipients.
8. Configure/test Auth providers and recovery emails, Firebase app registrations, Storage bucket, Firestore database, App Check providers/monitoring, Crashlytics, Analytics consent, and any selected Remote Config parameters in the existing project.
9. Deploy Firestore/Storage rules only after emulator tests cover public/private reads, role isolation, author ownership, immutable audit/delivery data, preference updates, notification read state, and Storage access.
10. Migrate in reversible batches with stable IDs, counts, checksums, and referential-integrity reports. Keep Django as rollback source until parity and production acceptance are signed off.

## Verification record

| Check | Result |
|---|---|
| Django full test suite | Passed: 122 tests in 236.591 seconds on 2026-11-01. |
| New Firebase UID-link regressions | Passed: 12 focused tests, including revocation checking, verified-email match, duplicate ownership, invalid/expired/revoked-token rejection, and unavailable configuration. Firebase token verification itself is mocked. |
| Django system checks | Passed: no issues identified. |
| Django migration consistency | Passed: `makemigrations --check --dry-run` reported no missing changes after adding `accounts.0003_customuser_firebase_uid`. |
| Existing FCM/auth backend tests | 28 focused tests passed; Firebase provider calls are mocked. |
| Client config identities | Repository config contents inspected without logging API keys; Android and iOS registrations match project `ven-app-eefd2` and requested app IDs. |
| Android/iOS config wiring | Source copies are now under the native app targets. Android Gradle Google Services plugin was already configured. iOS plist is included in Runner resources. |
| Android/iOS identifiers/branding | Android is `com.venapp.app`; iOS Runner source changed to `com.venapp.app`; native display labels are VEN APP. Build/signing not verified. |
| Flutter SDK | Blocked: active Flutter 3.19.0 / Dart 3.3.0; `pubspec.yaml` requires Dart `>=3.13.0 <4.0.0`, and the lockfile requires Flutter `>=3.47.0`. `pub get`, analysis, and tests stop at SDK validation. See `FLUTTER_SDK_COMPATIBILITY_REPORT.md`. |
| Firebase Emulator Suite | Not run. Firebase CLI, Node/npm, and emulator test harness are unavailable in this environment. |
| Firebase Auth | Backend identity-link bridge is tested with mocked token verification; Flutter Firebase Auth client login, provider, email verification, and password recovery are not integrated/live-tested. Phase 2 is gated on SDK compatibility. See `FIREBASE_AUTH_IMPLEMENTATION_REPORT.md` and `FIREBASE_AUTH_TEST_REPORT.md`. |
| Firestore, Storage | Not integrated or live-tested; rules remain fail-closed and have not been Emulator Suite-tested. |
| Firestore/Storage rules | Added as source; not deployed, syntax-validated by Firebase CLI, or emulator-tested. |
| FCM live send/device scenarios | Not run; no live Admin credential verification, APNs verification, or physical-device evidence. |
| API production | Not verified; prior route probes returned HTTP 404. |
| Backup/data migration | Not run; no verified production export/backup was available. |
| Blaze budget alerts | Not configured; no owner-enabled billing account or threshold/recipient approval. |

No claim is made that Firebase authentication, uploads/downloads, production data migration, Cloud deployment, or real push delivery is complete.

## Release/cutover gate

**Do not disable Django or call this a Firebase-only production deployment yet.** The current outcome is a safe preparation stage: matching native Firebase config wiring, requested identity/branding, deployable fail-closed rules, a model/API migration inventory, and explicit migration/cost controls. The data/auth/admin migration and cloud verification remain outstanding.
