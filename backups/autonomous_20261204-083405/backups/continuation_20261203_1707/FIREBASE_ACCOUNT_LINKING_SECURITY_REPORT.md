# Firebase Account-Linking Security Report

**Date:** 2026-11-01
**Scope:** Read-only inspection of the existing Django endpoint and its
mocked regression tests. No endpoint or account model changes were made.

## Existing server-side protections

The existing `POST /api/firebase/link/` endpoint:

- Requires an authenticated Django REST Framework session.
- Accepts only an ID token string of bounded length.
- Calls the Firebase Admin verifier, which uses
  `verify_id_token(..., check_revoked=True)`.
- Rejects invalid/expired/revoked tokens, unverified/missing email claims,
  and Firebase email that does not match the authenticated Django user's
  existing email.
- Rejects linking an account to a different Firebase UID and prevents a UID
  already linked to another Django user from being claimed again.
- Uses an atomic row lock and the unique `firebase_uid` database constraint;
  linking the same UID again is idempotent.
- Does not accept a client-supplied Django user ID, role, permission, or
  email-verification flag as authority.

The existing tests exercise these branches with a mocked verifier. They do
not prove live Firebase Admin credentials, revocation lookup, or deployed
configuration.

## Findings and limitations

No new security defect was introduced because no client or backend auth
source was changed. This is a bounded inspection of the existing linking
path, not a complete security audit.

**Blocking operational verification:** This workspace has no Firebase CLI,
no Firebase Console session, and no Firebase-related local environment
variables. Django expects `FIREBASE_PROJECT_ID` and
`FIREBASE_SERVICE_ACCOUNT_JSON`; the Render configuration declares external
secrets, but this workspace cannot confirm that the preview environment has
valid values for project `ven-app-eefd2`. Secret values were not accessed,
requested, or disclosed. The Firebase Console Email/Password provider state
is also unverified.

Because of that limitation, there was no live ID-token test and the Flutter
client linking flow remains unimplemented. Do not treat successful mocked
tests as evidence that the deployment is ready for account linking.

## Security status

| Area | Status |
|---|---|
| Existing endpoint authorization and server-side claim checks | IMPLEMENTED |
| Existing endpoint regression tests | TESTED_WITH_MOCKS |
| Firebase Auth client token acquisition/link request | BLOCKED |
| Firebase Emulator verification | NOT_IMPLEMENTED |
| Live Firebase/Render verification | BLOCKED |
| Production migration, deployment, or billing change | NOT_PERFORMED |

## Safe unblock conditions

Before implementing or enabling the client flow, an authorized project
administrator must confirm Email/Password is enabled and verification/reset
email actions are configured in Firebase Console for `ven-app-eefd2`. An
authorized Render operator must confirm privately that the preview service
has the expected Firebase Admin service-account configuration for the same
project. Do not paste credentials or token values into source, reports, or
chat. No Blaze upgrade is indicated by the official Firebase pricing page
for most Authentication options; phone authentication is a separate
paid-tier option and is not part of this requested email/password flow.
