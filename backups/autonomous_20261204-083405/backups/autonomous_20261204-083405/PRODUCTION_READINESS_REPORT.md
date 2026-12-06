# Production Readiness Report

> **Current architecture:** Firebase Spark only. This report's earlier
> migration-era findings are superseded by
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> and [FIREBASE_MIGRATION_STATUS.md](./FIREBASE_MIGRATION_STATUS.md).

## Final status

Status: Not production-ready. Spark-supported Firebase client flows exist, but
live project configuration, production data, device delivery, and Play Console
requirements have not been verified. Several privileged features remain
deferred because they cannot be implemented safely on Spark alone.

## Verified locally

- Firebase Auth and Firestore client paths are implemented in the Flutter app.
- Firestore rules deny client privilege escalation and protect owner-scoped data.
- Flutter tests, static analysis, and Auth/Firestore/Storage emulator rules tests
  passed as recorded in the current Spark architecture report.
- A signed local AAB was verified, but it has not been matched to Play Console
  signing credentials or submitted.

## Not yet verified in production

- Firebase Console project/plan/provider configuration, deployed Firestore
  rules/indexes, and production content or user data.
- Live Auth and Firestore operations, App Check enforcement, and real-device
  push receipt.
- Automated push sending, article moderation/publishing, and image uploads:
  intentionally unavailable under Spark-only constraints.
- Play Console upload-certificate match, store declarations, required public
  support/privacy/account-deletion URLs, and final submission review.

## Conclusion
The current repository is not a verified production release. The local build
and tests do not establish production readiness, and essential privileged
workflows require reconsideration of the Spark-only restriction before they
can be implemented safely.
