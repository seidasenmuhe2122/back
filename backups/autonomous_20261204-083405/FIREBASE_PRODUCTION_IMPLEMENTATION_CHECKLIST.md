# VEN APP Firebase Production Implementation Checklist

Status reflects repository and emulator work as of 2026-11-04. “Implemented” means local code/configuration exists; it does not mean deployed or verified against the live Firebase project.

## Implementation and verification

- [x] Firebase Functions backend configured for Node 22: feedback submission, device registration/removal, news/category/tag writes, authorized news deletion with Storage cleanup, feedback moderation, role assignment, owner-UID-gated superadmin bootstrap, notification dispatch, dashboard data, account deletion, and image-finalization optimization.
- [x] Firestore and Storage client rules restrict privileged writes and private image reads.
- [x] Flutter Firebase email/password auth, email verification/reset, session/profile sync, reauthentication before account deletion, and guest-mode-compatible flow.
- [x] Flutter feedback/device operations use callable Functions; admin authentication/dashboard use Firebase Auth and claims.
- [x] Firebase admin dashboard includes a pending-feedback queue with reviewed/resolved/rejected actions routed through the authorized moderation callable.
- [x] Android Play Integrity and iOS App Attest/DeviceCheck client providers are configured for release. Callable Functions enforce App Check by default; only the Functions Emulator bypasses it. Verify registered production apps/providers before deployment.
- [x] Firebase content administration includes server-authorized news create/edit/publish/unpublish/delete, category create/edit/activate/deactivate, tag create/edit, validation, search-token regeneration, and publication timestamp handling.
- [x] Release version checks and About/Contact/Terms/Privacy settings read and validate the public `appSettings/public` Firestore document; Firestore permits public reads only for that document and denies client writes. The prior Django-only HTTP path is retained for debug/legacy mode.
- [x] Firebase public-settings loading never enables AdMob without user consent and a non-sample production banner ID; migrated data intentionally contains no AdMob IDs, so ads remain off until the owner configures approved values.
- [x] News image selection, preview, JPEG compression, secure prepared Storage uploads, progress, retry through a new upload path, WebP finalization, Firestore reference synchronization, and replacement cleanup are wired into the Flutter admin screen.
- [x] Local migration export/dry-run covers mobile content, safely UID-mapped profile candidates, bookmarks, preferences, notification history, feedback, galleries, media metadata, and public settings. It never exports password hashes or device tokens and never copies media bytes.
- [x] Rules Emulator Suite: **13 tests passed, 0 failed** (Auth, Firestore, Storage).
- [x] Functions unit suite: **4 tests passed, 0 failed**; Functions Emulator Suite: **6 tests passed, 0 failed**, including CRUD, roles, Storage image optimization, notification suppression, token lifecycle and account deletion.
- [x] Functions Emulator regression after news deletion/tag administration: **6 passed, 0 failed**. The emulator test verifies unauthorized deletion rejection, admin tag create/edit, and article image cleanup.
- [x] Rules Emulator regression after public settings rules: **13 passed, 0 failed**; verifies public settings are readable, private settings are not, and clients cannot write public settings.
- [x] Public settings/ad policy unit tests: **7 passed**; version settings unit tests: **5 passed**, including valid migrated settings and rejection of invalid versions/store URLs.
- [x] Migration suite: **11 tests passed, 0 failed** with the Firestore Emulator enabled, including resumable/idempotent create-only import and conflict-path validation against `news/91`.
- [x] Final Flutter suite after content/settings changes: **101 passed**. Full analysis: **0 errors and 6 informational deprecation diagnostics** in `notification_service.dart` (analyzer exits 1 for infos); targeted analysis of changed Dart files reported no issues.
- [x] Functions build/unit tests and Functions Emulator Suite passed under isolated Node **22.23.4**; unit tests **4/4**, emulator tests **6/6**. The first emulator startup timed out during function discovery; a retry passed. System Node remains **26.13.0**.
- [x] Migration emulator suite: **11/11 passed**. Offline Python migration suite: **10 passed, 1 emulator-only test skipped**; Python compilation passed.
- [x] Read-only Firestore index listing succeeded: all five local composite indexes are present remotely (Firestore's implicit `__name__` fields are included in the remote listing). The default `eur3` Firestore database exists; the API reported `STANDARD` and `freeTier=true`.
- [x] No Firebase deployment, production notification, PostgreSQL export/import, production data change, commit or push was performed.

## Incomplete or unverified

- [ ] Check Firebase Console billing and deployed Firestore/Storage rules for project `ven-app-eefd2`. The indexes were verified, but rules were not readable through the available CLI.
- [ ] Deploy reviewed rules/Functions/Storage only after billing and production configuration checks. Review existing Storage objects first: objects missing `visibility=public` may be private under the current rules.
- [ ] Exercise the complete UI on physical iOS and Android devices, including picker permissions, upload interruption/retry and status rendering.
- [ ] Migrate maintenance-mode controls and owner-approved production ad IDs to an owner-reviewed Firebase configuration; ads remain disabled when no approved production settings are available.
- [x] Storage-trigger WebP processing, failed-upload status and stale/replaced-image handling are covered by Functions Emulator tests. Existing production Storage objects and orphan inventory remain unverified.
- [x] Expand migration coverage beyond categories/tags/articles; review an owner-approved dry-run report before any explicitly authorized production import. PostgreSQL remains the rollback/export reference.
- [ ] Validate account deletion, notifications, and complete client workflows on emulators and physical devices; no production notification was sent.
- [ ] Android release AAB remains unbuilt. The earlier audit's missing-signing-properties and external article-host blockers are obsolete: the existing local signing configuration now validates, and article sharing uses an app-owned URI. No AAB was built; the Firebase Spark service limitations remain.
- [ ] iOS release build/signing cannot be run on this Windows host; an Apple/Xcode machine, team provisioning and APNs credentials are required.
- [x] Node 22 runtime validated using an isolated user-temp installation; no system Node replacement or machine-wide configuration change was made.
- [ ] Verify App Check attestation on legitimate store-signed Android/iOS builds and confirm project-side App Check app registration/provider configuration before deployment. Callable enforcement is enabled in local Functions source; production deployment has not occurred.
- [ ] Review the six deprecated Firebase Messaging calls before migrating: `onRegistered`/`register` emit Firebase Installation IDs, while Functions currently store and send FCM registration tokens via `sendEachForMulticast`. A blind API rename would break the backend token contract; migration needs an end-to-end server/client design and physical-device validation.
- [ ] Complete the Firebase-version settings import only after a reviewed migration dry run; `appSettings/public` must exist for release version checks to display remotely managed version policy.
- [ ] Verify remote billing, quotas, monitoring, budget alerts and regional pricing. Budget alerts are not spending caps.
- [ ] Firebase CLI confirms project `ven-app-eefd2` is active under the current account. Functions listing failed with `Failed to list functions for ven-app-eefd2`; deployed Functions status is therefore unverified. Billing plan, actual Storage bucket availability/access, deployed rules, App Check enforcement, and Auth provider settings are also unverified. Local indexes match the remote indexes.

## Owner actions and missing production values

1. In Firebase Console, open project `ven-app-eefd2` → **Project settings** → **Usage and billing** → **Modify plan** → select **Blaze** and attach the authorized billing account if billing is not already linked. Verify the plan and bucket state before any deployment.
2. Provide/verify production Android release signing and iOS signing/provisioning, APNs credentials, production AdMob application/unit IDs, store privacy declarations, and any required production Firebase app configuration. No values were invented.
3. Decide the controlled first-superadmin UID and configure `SUPERADMIN_BOOTSTRAP_UID` only when ready to perform the owner-controlled bootstrap. The local emulator parameter file is blank.
4. Review the local dry-run export and import reports, including image references and skipped items, then give explicit final approval before any production import. Do not use the importer’s `--apply` mode before this approval.
5. Approve an exact deployment target/resource list after inspecting final diffs. No Hosting, production data, or unrelated resources should be deployed.

## Cost notes

For 40–50 optimized article images per month, the optimizer runs roughly once per image; retained storage grows by the total converted image bytes (for example, 0.5–1 MB each would add about 20–50 MB/month before retention or other media). Firestore reads/writes, image delivery/egress, retries and function duration depend on traffic and image sizes. Use free quotas where available, review Firebase/GCP billing metrics, and configure budget alerts, understanding they are notifications rather than hard caps.

## Safe local commands

- `python ops/data/export_django_to_json.py --dry-run` — read/validate/count only; does not write an export.
- `python ops/data/export_django_to_json.py --output-dir <secure-path> --check-images` — writes a read-only source snapshot and checks referenced legacy files; protect the output as sensitive data.
- `python ops/data/import_json_to_firebase.py --input-dir <secure-path>` — transform and validate only; no Firebase credentials or network writes are used.
- `firebase emulators:exec --project demo-ven-app --only auth,firestore,storage,functions "npm.cmd --prefix firebase/functions run test:emulator"` — Functions integration tests; the environment used here required setting `JAVA_HOME` to an installed Java 21+ runtime.
- `firebase emulators:exec --project demo-ven-app --only firestore "python -m unittest -v ops.data.test_firebase_migration"` — migration validation and create-only importer integration tests.

Do not run the importer with `--apply` or deploy production Firebase resources without the separate owner approvals described above.
