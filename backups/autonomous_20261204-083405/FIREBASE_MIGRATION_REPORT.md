# Firebase Migration Report

> **Historical report:** This describes an earlier migration baseline. Its
> Blaze-oriented rollout and statements that Firebase Auth is only a pilot do
> not represent the current owner-approved Spark-only architecture. See
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> and [FIREBASE_MIGRATION_STATUS.md](./FIREBASE_MIGRATION_STATUS.md).

## Summary
The repository contains a partially migrated Firebase-ready architecture, but it does not yet satisfy the final production acceptance criteria. A large amount of local hardening and validation is complete, but the final live Firebase rollout still depends on owner-controlled project configuration, billing activation, and release credentials.

## Implemented locally

- Hardened Django production settings and host validation
- Added safe media root, database, and HTTPS guards
- Added Firebase/Auth pilot scaffolding in the Flutter app
- Added notification service, token handling, and emulator-ready storage
- Added tests covering uploads, permissions, and security boundaries
- Added migration and rollback documentation under the project root and `ops/`

## Preserved behavior

- Existing Django business logic and admin logic remain in place
- The app design, UX, and existing roles are not redesigned
- Local and archive workflows remain intact until migration is verified

## Remaining migration blockers

- No verified Firestore and Storage deployment in the live Firebase project
- No verified production Firestore rules or Storage rules deployed and tested in emulator
- No verified Firebase Auth email/password flow on real devices
- No verified Firebase Cloud Functions deployment with production authorization
- No verified release signing or store metadata

## Conclusion
The codebase is migration-ready in the local environment, but not production-ready for live deployment. A safe release should proceed only after the owner completes the required Firebase Console, billing, and release setup actions.
