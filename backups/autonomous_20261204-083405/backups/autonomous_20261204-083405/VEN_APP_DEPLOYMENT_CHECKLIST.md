# VEN APP Deployment Checklist

**Status:** Release and production cutover are blocked. No deployment, billing
change, signing-key generation, or production data operation was performed.

## Firebase and backend

- [ ] Authenticate an authorized Firebase owner and verify project
  `ven-app-eefd2`, IAM, current plan, Firestore database/region, Authentication
  providers, FCM setup, and remote rules.
- [ ] Keep Django/Render out of the production fallback path. The app-owned
  `venapp://article/<id>` links work without a public website; verified HTTPS
  App Links are optional and require an owner-controlled domain.
- [ ] Decide on a trusted backend for Django business rules, admin, relational
  data, notification dispatch, and account linking. Cloud Run/Cloud SQL require
  Google Cloud billing setup; do not enable without explicit approval.
- [ ] Keep Firebase Auth pilot disabled until the production token bridge,
  verified account-linking behavior, duplicate-account handling, and
  authorization parity are tested.
- [ ] Back up and inventory the authoritative Django database and media before
  designing a migration. Reconcile IDs, relations, record counts, rollback,
  and user support plans before any production import.
- [ ] Keep Firestore rules default-deny for unmatched data. Test all read/write
  paths against the emulator and verify deployed rules before release.
- [ ] Firebase Cloud Functions and Cloud Storage for Firebase are unavailable
  under the Spark-only requirement. Their dependent admin, feedback, account
  deletion, notification dispatch, and image-management flows need a separately
  approved architecture before release; do not enable billing or silently
  remove those features.
- [ ] Keep all Admin SDK credentials server-side. Do not commit credentials,
  production tokens, signing keys, or passwords.

## Mobile builds

- [x] Existing Android upload keystore and ignored `key.properties` configured
  locally; Gradle `:app:validateSigningRelease` passed. Never regenerate it.
- [x] Release ads disabled; no production AdMob ID or website domain is
  required to configure Android.
- [ ] Build and verify a signed release AAB only after explicit authorization
  and resolution of the Spark service limitations.
- [ ] Verify Android Firebase app/provider config in the authenticated
  Firebase project; client files alone do not prove provisioning.
- [ ] Build and install a release candidate on supported physical devices,
  testing online API, offline cache, authentication, notification delivery,
  retries, deep links, and app lifecycle.
- [ ] Build/sign/validate iOS on macOS/Xcode and verify the owner-controlled
  bundle ID, Firebase plist, associated domain, and privacy declarations.
- [ ] Confirm store listing, privacy policy, data-safety declarations,
  consent behavior, and owner branding approval.

## Cost and authorization

- [x] No Firebase plan upgrade, billing enablement, paid infrastructure,
  production deployment, or live data migration was initiated.
- [ ] Keep Spark-only; do not enable Blaze or provision billable infrastructure
  without a separate explicit owner decision.
- [ ] Confirm projected usage and cost controls before any paid resource.

## Current readiness

Local Flutter tests and Functions unit tests pass. Firebase production
provisioning is unverified, the Spark-only plan cannot run the required
Functions/Storage workflows, and no signed AAB has been built. This project is
not ready for store release.

## Pricing references

- [Firebase pricing](https://firebase.google.com/pricing)
- [Cloud Storage for Firebase plan requirements](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)
