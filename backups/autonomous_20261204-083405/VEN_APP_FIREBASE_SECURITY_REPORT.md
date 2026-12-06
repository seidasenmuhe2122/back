# VEN APP Firebase Security Report

**Assessment date:** 2026-11-02  
**Scope:** Repository configuration and local Firebase Emulator Suite only;
no remote deployment, account, or live-data testing.

## Observed controls

- `firestore.rules` requires authenticated access for user profiles and
  notification preferences/history. User profile writes, article writes,
  notification creation/deletion, and all unmatched document operations are
  denied. Public category/tag reads and published article reads are allowed.
- Preference writes are limited to three Boolean fields for the caller's own
  document. Notification-history updates are limited to the caller's own
  `readAt` field with server request time.
- Article draft/admin/author access depends on `request.auth.token.role`.
  The trusted issuer, claim refresh/revocation lifecycle, and role parity with
  Django are unverified. These rules must not be used as a substitute for the
  Django permission model without server-issued claims and rule tests.
- `storage.rules` denies all reads and writes. This is safe default-deny
  behavior but provides no profile/media upload feature.
- Flutter does not contain a Firebase Admin SDK credential. Client Firebase
  config files identify the expected project and app IDs; they are client
  configuration, not proof of remote configuration or authorization.
- The Firebase Auth pilot is disabled in release mode and confines account
  linking to a local Django emulator/server.

## Emulator validation

The Auth, Firestore, and Storage emulators started with demo project ID
`demo-ven-app`. Local rules assertions passed:

- Unauthenticated read of public categories: HTTP 200.
- Unauthenticated write to notification preferences: HTTP 403.
- Authenticated owner write of Boolean notification preference: HTTP 200.
- Authenticated read of another user's preference: HTTP 403.
- Unauthenticated Storage object read: HTTP 403.

These are focused emulator checks, not a complete role/path matrix or evidence
that these rules are deployed remotely. No remote Firebase rules were changed.
Exact test commands/results are summarized in
[VEN_APP_TEST_REPORT.md](./VEN_APP_TEST_REPORT.md).

## Plan and exposure constraints

- Firebase CLI authentication was unavailable, so deployed rules, project
  plan, enabled services, and IAM could not be verified.
- Firebase's current Storage documentation says Cloud Storage for Firebase
  requires the Blaze plan; Spark projects cannot access buckets. No Storage
  integration or bucket operation was attempted.
- No billing plan change or paid deployment was performed.
- No live migration, Firestore writes, or Storage upload was performed.

## Required before release

1. Authenticate an authorized owner in Firebase CLI/Console and verify the
   actual project, plan, Firestore database, enabled auth providers, FCM
   settings, and deployed rules.
2. Establish and test the server-controlled role/custom-claims issuer.
3. Add repeatable allow/deny tests for every Firestore rule path, including
   anonymous callers, cross-user access, malformed fields, and each role.
4. Keep Storage denied until a billing decision is explicitly approved and
   per-user path/type/size rules are reviewed and tested.
5. Add App Check and abuse/privacy controls before accepting public writes.
6. Preserve trusted server enforcement for admin actions, FCM targeting,
   account linking, notification sends, and moderation.

**Conclusion:** No exploitable remote rule behavior was tested or asserted.
The checked-in rules are restrictive by default, but production security is
unverified and the current rules are not a complete backend migration.
