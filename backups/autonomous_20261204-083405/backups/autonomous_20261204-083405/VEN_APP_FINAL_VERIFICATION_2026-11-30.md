# VEN APP — Final integrated source audit (2026-11-30)

## Target architecture

- Firebase Spark + Firebase Authentication + Cloud Firestore are the application data plane.
- Render/Django is restricted to the authenticated FCM notification gateway and health check.
- No Firebase Storage, Cloud Functions, Blaze billing, paid database, or paid media provider is introduced.
- Existing app screens, branding, navigation, roles, and content workflows must be preserved.

## Source corrections in this pass

1. Fixed the app-version settings field mismatch. The Admin Dashboard persists `latestAppVersion` and `minimumAppVersion`; the version checker now reads those canonical fields and remains backward-compatible with the earlier `latestVersion` / `minimumRequiredVersion` document shape.
2. Added a regression test for the canonical Admin Dashboard version fields.
3. Hardened Firebase Admin role lookup so an `adminRoles/{uid}` document with `active: false` is rejected during the initial admin session authorization, rather than passing the first role lookup and failing only on later Firestore access.

## Checks actually executed in this workspace

| Check | Result | Notes |
|---|---|---|
| Python `compileall` | PASS | Syntax compilation only; does not prove Django runtime correctness. |
| `firebase.json` JSON parse | PASS | Parsed successfully. |
| `firestore.indexes.json` JSON parse | PASS | Parsed successfully. |
| Render YAML parse | PASS | Parsed successfully. |
| Android XML parse | PASS | Parsed successfully. |
| iOS plist parse | PASS | Parsed successfully. |
| Secret-file inventory | PASS | No JKS/keystore, key.properties, service-account JSON, or `.env` file found; `.env.example` is intentionally included. `google-services.json` is the Firebase client configuration, not a service-account private key. |
| Flutter/Dart analysis and tests | BLOCKED | Flutter and Dart executables are not installed in this runtime. |
| Django checks and tests | BLOCKED | Django, DRF, and Firebase Admin Python packages are not installed in this runtime. |
| Firestore Rules Emulator tests | BLOCKED | Firebase CLI/Emulator are not installed; deployed project rules were not accessed. |
| Signed Android APK/AAB | BLOCKED | Flutter/Android build toolchain and the owner's private signing setup are not available here. |
| Live FCM and device tests | NOT RUN | No production credentials or connected device were used. |
| Legacy-data migration rehearsal | NOT RUN | No database backup/export or production credentials were supplied; no production data was read or modified. |

## Important remaining production gates

1. Run `dart format --output=none --set-exit-if-changed lib test` and `flutter analyze` using the project's supported Flutter SDK.
2. Run the full Flutter unit/widget/integration test suites, including the new version-settings regression test.
3. Install Python requirements in a clean environment; run `python manage.py check --deploy` and the full Django notification-gateway tests.
4. Run Firestore Rules and index tests in the Emulator Suite with subscriber, editor, active superadmin, inactive superadmin, and unauthenticated identities. Verify both permitted and denied operations.
5. Rehearse the legacy SQL-to-Firestore migration against a verified backup and a non-production Firebase project. Compare counts, relationships, content, timestamps, account IDs, and image bytes before any cutover.
6. Confirm Firebase Console configuration for project `ven-app-eefd2`, including Spark plan, Auth provider/email verification, Firestore region/rules/indexes, App Check, FCM topic subscription, and the existing superadmin role claim/document.
7. Confirm Render secrets (`FIREBASE_PROJECT_ID`, `FIREBASE_SERVICE_ACCOUNT_JSON`) are configured for the same Firebase project; test gateway token validation, inactive-role rejection, idempotency, rate limiting, failure persistence, and actual device delivery.
8. Build release APK/AAB using the owner's private upload key locally; verify the upload certificate against Play Console and test install/upgrade, account login, content, image selection/display, Admin/Editor access, settings, feedback, analytics, notification delivery, and account deletion on supported devices.
9. Complete owner-controlled Play Console declarations and review the privacy policy, Data Safety, target audience, content rating, account deletion URL, support contact, and store listing.

## Release decision

**Not yet certified production-ready.** This workspace does not contain the Flutter/Dart toolchain, Django dependencies, Firebase Emulator, signing credentials, production Firebase access, or a connected device. Therefore it is not possible to truthfully mark the complete app as fully tested or issue a verified signed release from this runtime.

No production Firebase rules/indexes/hosting deployment, Render deployment, production data write/delete, Git operation, or Play Store submission was performed. Keep existing production data and legacy backups until migration rehearsal, reconciliation, and rollback have all passed. Keep private signing keys and Firebase service-account credentials outside source control, chat, and release archives.

## Additional verification tooling prepared in this pass

- Added `scripts/setup-and-verify-windows.ps1` for Windows 10/11. It bootstraps missing Flutter stable, JDK 21, Node.js LTS, Python 3.12/3.13, Android SDK API 36/build tools/NDK, Firebase CLI, then runs Dart formatting, Flutter analysis/tests, Django checks/tests/migration drift, Firestore Emulator rules tests, and signed APK/AAB builds when the owner's local signing files are present.
- Added `firestore-tests/firestore.rules.test.cjs` with emulator cases for public published/draft reads, editor publishing and delete denial, superadmin deletion, inactive role denial, token/document role mismatch, client-side admin-role forgery denial, owner-only user/bookmark writes, and default-deny behavior.
- Added `TOOLCHAIN_AND_VERIFICATION_GUIDE_AM.md` with setup and migration safety steps.
- Static syntax checks run on the new Node test file (`node --check`) and JSON package manifest parsing passed. The PowerShell script and Firestore Emulator tests have **not** been executed in this Linux runtime.
- Attempted to reach the official Flutter SDK download endpoint; DNS resolution failed (`Could not resolve host: storage.googleapis.com`). No network proxy is configured. Therefore SDKs and dependencies could not be downloaded in this runtime; no test result is represented as passed.

## Legacy migration command inspection

The repository already contains `news/management/commands/migrate_legacy_data_to_firestore.py`. It defaults to dry-run, requires `--apply` plus `--confirm-firestore-write` and an exact `ven-app-eefd2` project confirmation for writes, skips existing documents by default, and never deletes legacy SQL records or creates Firebase Auth users/roles/claims. It must be rehearsed using a verified SQL backup and a non-production Firebase project before any production write. The current runtime has no database backup/export, Firebase service-account credential, or remote project access, so no production inventory, dry-run against the real source database, or migration was performed.
- Audited the existing legacy migration command and added a pre-write Firestore schema guard. It now reports Category/Tag/Article field-limit and article-status violations in dry-run output and blocks `--apply` before any Firestore write if those rule-incompatible values exist. Added Django `SimpleTestCase` coverage for valid records, over-limit Category/Tag/Article fields, and invalid article statuses. These new Django tests are syntax-compiled only here; they still require the Windows verification run for runtime confirmation.
