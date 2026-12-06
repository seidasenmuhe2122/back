# VEN APP Firebase-First Security Architecture

**Assessment date:** 2026-11-01
**Status:** Design proposal only; no Firebase rules/resources/deployments or source changes made.

## Existing repository rules/configuration findings

- `firebase.json` references `firestore.rules` and `storage.rules`. These files are untracked in the current worktree; whether they are deployed to `ven-app-eefd2` is **UNVERIFIED**.
- The checked-in Firestore rules are default-deny for unmatched documents and all writes except a user-scoped, allowlisted notification-preference write and `readAt`-only notification-history update. They allow public category/tag reads, published article reads and some owner/role-based reads. The rules read `request.auth.token.role` for author/editor/admin access. The trusted process issuing/removing this claim, schema compatibility, and rule tests are **UNVERIFIED**.
- The checked-in Storage rules deny all reads and writes. This is safe as a deny-by-default baseline but does not support uploads or reads; no Storage migration is implemented. Storage itself is billing-blocked under Spark.
- These rules have not been tested with the Emulator or confirmed as deployed. Do not infer the deployed production authorization policy from source files.

## Trust boundaries and production components

1. **Flutter client:** Public/untrusted runtime. It can hold Firebase client configuration and a short-lived Firebase ID token, but never service-account credentials, admin secrets, privileged roles as authority, FCM server credentials, or trusted business state.
2. **Firebase Authentication:** Identity provider. Email/password non-phone authentication is owner-reported enabled. Client SDK manages credentials/refresh; server validates ID token signature, issuer, audience/project, expiry, UID and verification state. Apply revocation checks for account linking and high-risk/security-sensitive flows. Firebase Auth persistence is not proof of authorization.
3. **Cloud Run API/admin backend:** Trusted enforcement point. Verify Firebase ID tokens with the Admin SDK; independently resolve UID to canonical account/role and current status. Enforce authorization, validation, rate limits, transaction boundaries, audit, and privacy. Do not trust client-sent user IDs, roles, `email_verified`, moderation status or device ownership.
4. **Firestore/Cloud SQL:** Data stores. Use Firestore rules for direct least-privilege user operations, plus server authorization for privileged logic. Cloud SQL must be private and accessed by scoped service identity, not from Flutter.
5. **Cloud Storage:** Object store; blocked on Spark until owner authorizes Blaze. Rules restrict upload/read paths; backend verifies editorial role, file size/type, ownership, path, checksum and lifecycle.
6. **FCM:** Delivery transport, not an authorization system or durable notification history. Server chooses recipients and persists history/delivery receipts.
7. **Project/IAM/secret plane:** Separate human/project administration from app identity. Use individual human accounts, least-privilege IAM, MFA, audit logs, protected deployment identities and Secret Manager; no shared service-account keys in source or mobile binaries.

## Authentication and account-link protocol

### Existing account bridge

The current Django bridge is a useful transition control: requires authenticated DRF user, verifies Firebase ID token with revocation checking, requires `email_verified == true`, requires case-insensitive email match, rejects duplicate Firebase UID and different UID relink, and is idempotent for same UID. Keep these server checks in any Cloud Run port and preserve unique UID constraint/atomic account update.

1. Establish the legacy Django account session; identify account only from authenticated server-side principal.
2. Obtain Firebase ID token from official Firebase Auth SDK. Never send Firebase password to Django or log token.
3. Send token over HTTPS in request body to authenticated account-link endpoint; avoid query strings/analytics.
4. Server verifies token, revoked status, project, time, UID and verified email; compares only to existing canonical account email; commits unique UID mapping atomically.
5. Return generic conflict guidance for unverified/mismatched/already-linked identities. Never silently unlink/relink or create another Django user. Keep recovery/manual support and audit.
6. API calls authenticate by Firebase ID token after explicit migration; server resolves UID to same canonical legacy user and role. During dual auth, define precedence and deny if account mapping inconsistent.

### Session expiration and logout

- ID tokens expire and refresh through Firebase SDK; server rejects expired/invalid tokens. Client must handle auth stream/token refresh, one bounded refresh/retry for safe idempotent requests, and explicit sign-in on revocation/disabled account.
- Firebase sign-out clears local auth state but does not automatically revoke every already-issued ID token. For compromised/high-risk sessions use Admin revocation/session policy, refresh-token revocation and account status checks as appropriate.
- Maintain distinct FCM token cleanup and Django/Cloud SQL session logout. Never log passwords, ID/refresh tokens, FCM tokens, service-account JSON, auth headers or personal message bodies.
- Do not conflate App Check token, Firebase Auth token and FCM registration token.

## Role, permission and admin controls

- Canonical role remains server-side while Django data/admin is retained. Server maps stable internal user ID and Firebase UID; client-provided role fields are ignored.
- Firebase custom claims, if later used, are set exclusively by a privileged server after role change and refreshed before use; they are a coarse token snapshot, not mutable profile fields or the only high-impact authorization check. Remove stale privilege claims when roles change.
- Rules can consult server-issued claim values only after validating their provenance; do not permit self-write to role/claims. Deny direct client writes to articles' publication fields, system settings, audit logs, notification campaigns/deliveries, user reports resolution, roles, dashboard aggregates, and subscriber lists.
- Admin UI is a separate privileged app/API behind server authorization (Cloud Run IAM/IAP where suitable and app roles), MFA, step-up for role grants, two-person review for superadmin if feasible, immutable audit, alerting, and emergency access procedure. Firebase Console project Owner is infrastructure administration, not editorial-admin delegation.
- Recreate every admin bulk action with server checks; do not treat an obscure URL as access control.

## Firestore Security Rules design invariants

No replacement ruleset is proposed here because the future collection schema is not finalized. The current checked-in rules are only a restrictive baseline and have not been Emulator-tested. Minimum future ruleset design:

- Start with global deny; add narrowly scoped matches; no broad authenticated-user wildcard.
- Public read only for published articles and active public categories/tags; drafts/review/archived restricted by server role/owner rules.
- Users can read/update only allowlisted own profile/preferences fields, with UID path match and field/type/length validation. Never allow role, legacy ID, `firebase_uid`, staff flags, permissions, email verification, moderation, audit, counters or billing fields from clients.
- Likes/bookmarks/notification receipts keyed to authenticated UID, idempotent IDs, immutable parent references, and bounded document size. User can't forge article content or change recipient.
- Comments/reports only create for own UID with server-derived identity and initial status; moderation statuses read/write restricted to backend/admin.
- Direct client writes disabled for global settings, newsletters, campaign sends, push delivery, roles, audit trail and metrics.
- Validate schemas and immutable fields on updates; constrain queries/index access to prevent unauthorized collection enumeration.
- Admin SDK bypasses Firestore Security Rules: all server endpoints must enforce independent access control and validation.
- Deploy only after Emulator Suite allow/deny tests, code review, static rules tests and production rule simulation. A default “signed-in can read/write everything” policy is not acceptable.

## Cloud Storage rules design invariants

Storage is blocked by Spark plan as of 2026-02-03. Before any authorized rollout:

- Separate `public/article-media/{articleId}/...` (published read only) from `private/users/{uid}/...`; private files require owner and purpose-specific authorization.
- Editorial upload requires Cloud Run server authorization or trusted custom claim; client cannot set publication state or overwrite an unrelated user's path.
- Validate allowed MIME types, byte limits, extension/content agreement, image decode, metadata and antivirus/content policy in server pipeline; never trust filename or client `contentType`.
- Avoid public long-lived download tokens for private material; store object paths and use authenticated access/signed URLs with short expiry where appropriate.
- Define object naming, versioning, retention/delete and rollback; use bucket IAM least privilege and uniform access/public access prevention as appropriate.
- Firebase Storage Rules are not a replacement for server-side business checks and are not available under current Spark constraint for new/maintained bucket access.

## App Check, abuse prevention and API security

- App Check attests that requests are from the registered app/provider; it does not prove user identity or role. Register Android Play Integrity and Apple provider with correct signing/bundle setup; use debug provider only in local/dev and never ship debug tokens.
- Roll out in observe/monitor mode; inspect legitimate app/device metrics; then enforce one resource at a time with rollback. Confirm provider quotas and supported devices first.
- For custom Cloud Run endpoints, separately verify App Check tokens server-side if chosen, along with Firebase Auth; App Check does not replace auth or authorization.
- Rate limit sign-in, registration, password reset, feedback, comments, report submissions, search, and campaign operations. Add anti-automation controls, bounded request/body sizes, pagination, quotas and retry backoff. Do not leak account existence in recovery responses.
- Use TLS, safe CORS, CSRF/session controls for web admin, secure headers, input validation, rich-text sanitization, idempotency, and structured logs with credential/PII redaction.
- Audit role changes, publishing, campaign target/dispatch, preference changes, account linking and all export/data deletion actions.

## Secrets and operational posture

- Mobile Firebase config/API key is not a service-account credential, but still apply API restrictions/appropriate Firebase rules and avoid exposing other secrets.
- Store Firebase Admin credentials only in Secret Manager or workload identity. Prefer keyless service identity where supported; if a key is unavoidable, rotate, restrict, monitor and never expose its value.
- Separate dev/test/preview/prod Firebase projects and service accounts, Firestore data, FCM/APNs credentials, App Check debug configuration, secrets and deployment pipelines.
- Use least privilege for Cloud Run service account, build service account, humans and CI; prohibit broad Owner/Editor for runtime; enable audit logs and alert on IAM changes.
- Backups, PITR and restore tests are billable for Firestore and/or Cloud SQL; do not enable without approved cost review. Keep export encryption, retention and access review.
- Budget alerts are not guaranteed spending caps. Set quotas and operational limits; separate billing alerts from service availability.

## Security test gates

1. Firebase Auth emulator tests: wrong password, disabled account, unverified email, expired session, password reset, email enumeration, repeated failures.
2. Admin SDK mock/integration: invalid/expired/revoked token, wrong audience/project, UID/email mismatch, duplicate UID, already-linked UID, disabled user, network outage and retry.
3. Firestore Rules emulator matrix: anonymous/public published read, drafts deny, owner-only profile/preference/receipt operations, malicious field injection, role escalation, cross-user access, collection enumeration, oversized input.
4. Storage Rules emulator matrix before Blaze gate: unauthenticated/private denial, user path isolation, size/content type limits, role check, overwrite/delete, leaked URL behavior.
5. API authorization: role × endpoint × method matrix, stale claims, role revocation, unauthenticated, App Check missing/invalid, rate limits, idempotency, audit redaction.
6. Admin operation tests: every existing Django admin operation, including batch publishing/moderation/send, role/superuser rules, import/export, audit trail and recovery.
7. Disaster recovery and cost/abuse load tests in isolated project; no production data, billing or resource changes in this read-only phase.

## Official references (accessed 2026-11-01)

- [Firebase Auth for Flutter](https://firebase.google.com/docs/auth/flutter/start)
- [Firebase Auth session management](https://firebase.google.com/docs/auth/admin/manage-sessions)
- [Firestore Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [Cloud Storage Security Rules](https://firebase.google.com/docs/storage/security)
- [App Check overview](https://firebase.google.com/docs/app-check)
- [App Check Flutter providers](https://firebase.google.com/docs/app-check/flutter/default-providers)
- [Firebase Admin verify ID tokens](https://firebase.google.com/docs/auth/admin/verify-id-tokens)
- [Firebase pricing and plan behavior](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans)
- [Budget alerts and spend caps](https://firebase.google.com/docs/projects/billing/avoid-surprise-bills)
