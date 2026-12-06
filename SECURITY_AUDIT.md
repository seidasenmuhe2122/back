# VEN APP — Security Audit
## 2026-12-04 continuation evidence

- Account-linking: PASS local trace, 16/16 Django regression tests; no confirmed exploitable vulnerability found and no source change made.
- Firestore rules emulator: PASS, 12/12 tests after emulator startup and rerun.
- npm production dependencies: PASS, 0 vulnerabilities.
- npm development dependencies: FAIL, 10 unresolved findings; no force upgrade or audit suppression used.
- Live Firebase/Render: BLOCKED by unauthorized/unauthenticated external access; no live resources changed.
- Secret/signing scan: no key.properties or keystore found in `C:\VEN_APP`; no credentials created or exposed.
## Continuation update — 2026-12-03

- Firebase account-link security report was reopened and traced to
  `news.views.FirebaseIdentityLinkView`, `news.firebase_auth`, the Flutter
  Firebase admin auth service, and the route/test coverage.
- No confirmed exploitable vulnerability was found in the link endpoint.
  Existing authentication, revocation checking, verified-email match,
  UID-conflict handling, row locking/unique constraint, and role preservation
  are covered by 16 passing focused tests.
- No source change was justified; no account, login, recovery, role, or live
  Firebase behavior was changed.
- The legacy Django link route has no caller in the active Flutter tree; the
  Flutter admin sign-in and Firestore role authorization remain separate.
- Full npm audit: 10 findings remain (1 low, 3 moderate, 6 high). Advisory
  families: `@grpc/grpc-js` (GHSA-m9gg-hp2v-232j,
  GHSA-f596-whhp-79r4), `diff` (GHSA-73rr-hh4g-fpgx), `glob`
  (GHSA-3g3m-2fjr-6pw4), `minimatch` (GHSA-g3hv-75wg-m249,
  GHSA-c859-jr93-m5j4), and `serialize-javascript` (GHSA-5c6j-r48x-rmvq,
  GHSA-qj8w-gfj5-8c6v, GHSA-m5mm-p8h7-m29v). The full npm tree is test/
  emulator tooling; `npm audit --omit=dev` remains zero vulnerabilities.
- `npm audit fix --dry-run` found no compatible changes. No forced major
  upgrades or overrides were applied.
- A configured JKS upload keystore exists in the independent
  `C:\VEN-APP\flutter_integration\android` tree and keytool confirmed a valid
  private-key entry. The active `C:\VEN_APP` Android project has no local
  signing config. Ownership and Play Console certificate match are not
  verified; the key was not copied or used.
- Android SDK/ADB and live Firebase/Render verification remain blocked.

## 2026-12-03 verification update

- Firestore default-deny emulator suite: PASS, 12/12 tests.
- Public news, draft protection, editor/super-admin role behavior, trusted
  role-registry write protection, subscriber profile creation, bookmarks,
  cross-user access, and unmapped collections were exercised locally.
- Production npm dependencies: 0 vulnerabilities.
- Full emulator/development npm audit: 10 findings remain (1 low, 3 moderate,
  6 high). Forced upgrades may change the emulator/toolchain and were not
  applied.
- No private key, keystore, or service-account credential value was found or
  disclosed in source. Public Firebase client configuration remains in the
  intended Android/iOS configuration files.
- `.env.example` contains placeholders only.
- Live Firebase CLI authentication and live Render/Firebase credential
  verification remain BLOCKED.
- No Firebase rules, Django/Render configuration, live user role, or
  production data was deployed or modified.

## Verified controls

- Firestore rules deny client writes to `adminRoles`.
- Active/verified Super Admin and Editor authorization is enforced in the emulator suite.
- Inactive admins and mismatched token/document roles are denied.
- Subscriber users can create only their own profile and own bookmarks.
- Unmatched collections deny access by default.
- Public published news reads pass; draft reads remain denied.
- Firebase test dependencies contain no runtime audit findings.
- Focused static asset and production database configuration defects were repaired.

## Findings

- Legacy Django tests and public/admin routes do not match the notification-gateway-only URL configuration. This is an architectural/test stale-state issue, not proof of an exploitable route.
- Full emulator development dependencies report 10 audit findings. These were not forced through breaking dependency changes.
- Live Firebase project rules, Auth providers, App Check, custom claims, and deployed configuration remain unverified.
- Render Firebase Admin credentials remain unverified and must not be viewed or pasted in reports.

## Security constraints respected

No production data was read or modified. No production rules or Hosting were deployed. No secrets were printed or copied into source. No signing keys or service-account credentials were created or changed.

## 2026-12-04 verification

- Reopened `FIREBASE_ACCOUNT_LINKING_SECURITY_REPORT.md` and retraced its
  findings. No exploitable vulnerability was confirmed in the linking path;
  `FirebaseIdentityLinkTests` passed: 16 tests, 17.955s, system check clean.
- Firestore Rules Emulator suite passed: 12/12 tests. The emulator ran only
  on loopback and shut down after the test command.
- `npm audit` exited 1 with 10 development-tooling findings (1 low, 3
  moderate, 6 high). `npm audit --omit=dev` exited 0 with 0 findings.
  Findings include the Firebase/Firestore/`@grpc/grpc-js` dependency chain,
  rules-unit-testing, and Mocha's `diff`, `glob`, `minimatch`, and
  `serialize-javascript` dependencies.
- Advisory-by-package detail from the final `npm audit --json`:

  | Package (installed version) | Severity | Advisory evidence |
  |---|---|---|
  | `@firebase/firestore` (4.8.0) | HIGH | Inherits vulnerable `@grpc/grpc-js` |
  | `@firebase/firestore-compat` (0.3.53) | HIGH | Inherits Firestore findings |
  | `@firebase/rules-unit-testing` (4.0.1) | HIGH | Inherits Firebase/Firestore findings |
  | `@grpc/grpc-js` (1.9.16) | HIGH | GHSA-m9gg-hp2v-232j; GHSA-f596-whhp-79r4; fixed upstream at 1.13.6 |
  | `diff` (7.0.0) | LOW | GHSA-73rr-hh4g-fpgx; affected through 8.0.2 |
  | `firebase` (11.10.0) | HIGH | Inherits Firestore findings |
  | `glob` (10.5.0) | MODERATE | GHSA-3g3m-2fjr-6pw4 |
  | `minimatch` (9.0.9) | MODERATE | GHSA-g3hv-75wg-m249; GHSA-c859-jr93-m5j4 |
  | `mocha` (11.8.0) | MODERATE | Inherits `diff`, `glob`, `minimatch`, and `serialize-javascript` findings |
  | `serialize-javascript` (6.0.2) | HIGH | GHSA-5c6j-r48x-rmvq; GHSA-qj8w-gfj5-8c6v; GHSA-m5mm-p8h7-m29v |
- `npm audit fix` without `--force` did not remediate the findings;
  `npm update` made no version changes. The lockfile hash still matches both
  existing backups. No breaking upgrade or override was applied because the
  available fixes require incompatible dependency ranges/major changes.
- A JKS candidate outside the active project passed keytool inspection and
  contains a currently valid private-key entry. Its NTFS owner cannot be
  confirmed as the current owner; it was not copied or used. The active
  project's `android/key.properties` and keystore are absent.
- Android SDK/ADB were not found. The active Android project cannot be
  release-built in this environment. No device or production account was
  accessed.
- Authorized Firebase project/app listing was unavailable; the CLI reported
  unauthenticated during the local emulator run. Public read-only Render
  requests to `/healthz/` and `/api/` both returned HTTP 404. No live
  configuration, credentials, data, rules, or deployment were changed.
