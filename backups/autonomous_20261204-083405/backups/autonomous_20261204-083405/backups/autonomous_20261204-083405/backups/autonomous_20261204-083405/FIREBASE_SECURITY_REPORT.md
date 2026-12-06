# Firebase Security Report

> **Historical report:** This review predates the current Firebase Auth and
> Firestore client implementation and rules tests. It is not a review of the
> current Spark implementation. See
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> for current controls and verification limitations.

## Security posture

The repository has been hardened to fail closed at the application boundary, but it has not reached a live production Firebase deployment.

## Local hardening already present

- Django production settings reject wildcard hosts and Render preview hosts
- HTTP-only or insecure deployment configuration is blocked in production settings
- Media root and DB configuration require explicit production values
- Image upload limits and validation are enforced in the Django path
- Firebase emulator and Auth pilot are configured for safe local testing

## Production protections needed

- Default-deny Firestore rules
- Default-deny Storage rules
- App Check integration where supported
- Admin-only functions via Cloud Functions
- Firebase ID token validation on trusted server code
- No client-side privileged role assignment
- No private keys or service account credentials in the Flutter app

## Risk summary

The primary risk is not code leakage; it is production configuration drift and missing owner-controlled Firebase Console setup. Until the live project is configured and emulator-tested, the app cannot be labeled secure for production.
