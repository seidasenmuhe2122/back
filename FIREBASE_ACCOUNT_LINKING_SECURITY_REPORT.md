# Firebase Account-Linking Security Report

**Original review date:** 2026-11-01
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

**Blocking operational verification:** A Firebase CLI is installed locally,
but it is not authenticated. There is no Firebase Console session and no
Firebase-related local environment variables. Django expects `FIREBASE_PROJECT_ID` and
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

## 2026-12-03 follow-up verification

The report's security claims were checked against the active Django
implementation and the Flutter client:

- `news.views.FirebaseIdentityLinkView` authenticates through the configured
  Django REST Framework Session/Token authentication and does not accept a
  client-supplied Django user ID or role.
- `news.firebase_auth.verify_firebase_id_token` calls Firebase Admin
  `verify_id_token` with `check_revoked=True`.
- The endpoint requires a non-empty UID, non-empty email, and literal
  `email_verified == True`; the verified Firebase email must match the already
  authenticated Django user's existing email.
- Database updates lock the authenticated user row, reject relinking to a
  different UID, and reject a UID already assigned to another user. The
  unique UID constraint is also handled on concurrent conflict.
- The update changes only `firebase_uid`; it does not change account identity,
  role, staff/superuser flags, or user permissions.
- The Flutter tree contains Firebase admin sign-in and Firestore role checks,
  but no call to `/api/firebase/link/`. No existing login, registration, or
  account-recovery flow was changed or disabled.

**Confirmed exploitable vulnerabilities: none found in the reviewed linking
path.** No source change was warranted. The existing
`FirebaseIdentityLinkTests` regression group was run:

```text
Ran 16 tests in 20.146s
OK
System check identified no issues (0 silenced).
```

Coverage includes authentication required, verified matching email, invalid,
expired, and revoked tokens, account/UID conflicts, idempotency, invalid input,
emulator configuration guards, and preservation of existing Editor role and
permissions. These tests mock Firebase Admin token verification; they do not
prove live Firebase/Render configuration or a real Firebase-issued token.

| Area | Updated status |
|---|---|
| Local endpoint authorization and linking rules | PASS — source trace |
| Account-link regression tests | PASS — 16 tests |
| Confirmed exploitable findings | None |
| Flutter caller for legacy link endpoint | NOT IMPLEMENTED / NOT USED by active Flutter tree |
| Live Firebase/Render verification | BLOCKED — owner-authorized access required |
| Production changes | NOT PERFORMED |
## 2026-12-04 autonomous continuation result

The complete report was reopened again and the actual active implementation was traced. The result is unchanged: no confirmed exploitable account-linking vulnerability was found in the local code.

- `news/views.py` derives UID and email only from server-verified claims and requires an authenticated Django/DRF identity.
- `news/firebase_auth.py` uses `verify_id_token(..., check_revoked=True)`.
- Only `firebase_uid` is mutated after row lock, email match, UID conflict, and integrity checks.
- Existing role, staff, superuser, permission, and account IDs are preserved.
- No source change was warranted.
- Captured rerun: 16 tests in 22.743 seconds, OK.

Status: account-link local implementation PASS; live Firebase/Render verification remains BLOCKED and production configuration was not changed.
## 2026-12-04 continuation

The full report was reopened and each claim was traced to the active
implementation and regression tests:

- `news/views.py:136` (`FirebaseIdentityLinkView`) requires an authenticated
  request, accepts only a bounded ID-token string, verifies it server-side,
  requires a verified email matching the existing account, and derives the
  Firebase UID only from verified claims.
- The database transaction locks the authenticated user, refuses replacement
  of an existing different UID, checks for another account already using the
  UID, and handles the unique-constraint race. The only persisted field is
  `firebase_uid`.
- `news/firebase_auth.py:51` uses Firebase Admin `verify_id_token` with
  `check_revoked=True`.
- `news/tests.py:502` (`FirebaseIdentityLinkTests`) covers authorization,
  malformed/invalid/expired/revoked tokens, verified-email matching, UID
  conflicts, idempotency, emulator guards, and preservation of account ID,
  Editor role, staff/superuser flags, and permissions.
- The active Flutter tree has no caller for `/api/firebase/link/`; the
  existing login, registration, recovery, Super Admin, and Editor flows were
  not changed.

Command run:

```text
.venv\Scripts\python.exe manage.py test news.tests.FirebaseIdentityLinkTests
Ran 16 tests in 17.955s
OK
System check identified no issues (0 silenced).
```

**Confirmed exploitable vulnerabilities: none.** No vulnerability-specific
regression test or source change was warranted. The existing 16 tests pass;
they mock token verification and do not establish live Firebase readiness.

Read-only external checks were attempted without accessing or changing
credentials or production data. Firebase CLI project/app listing returned
exit code 1, and the local emulator command warned that the CLI was not
authenticated; live Firebase configuration is therefore **BLOCKED**. Public
GET requests to `https://ven-app.onrender.com/healthz/` and
`https://ven-app.onrender.com/api/` both returned HTTP 404, so live Render
configuration is also **BLOCKED**. No deployment, account, rules, or
credential changes were performed.

| Area | 2026-12-04 status |
|---|---|
| Local account-link implementation trace | PASS — no confirmed vulnerability |
| Account-link regression tests | PASS — 16 tests |
| Authentication, account recovery, and role behavior | PRESERVED — no source change |
| Live Firebase configuration | BLOCKED — authorized read-only CLI access unavailable |
| Live Render health/API routes | FAIL — both read-only GETs returned HTTP 404 |
| Production changes | NOT PERFORMED |
