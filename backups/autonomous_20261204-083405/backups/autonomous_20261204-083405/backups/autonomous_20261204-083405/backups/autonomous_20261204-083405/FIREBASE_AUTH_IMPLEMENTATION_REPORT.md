# Firebase Auth Client Implementation Report

> **Historical report:** The assessment below records the 2026-11-01
> repository state and predates the current Flutter Firebase Auth client. Its
> blocker and implementation-status statements are no longer current. See
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
> and [FIREBASE_MIGRATION_STATUS.md](./FIREBASE_MIGRATION_STATUS.md) for
> current implementation and verification limits.

**Status:** BLOCKED - client implementation not started
**Date:** 2026-11-01
**Firebase project identified by client config:** `ven-app-eefd2`
**Android/iOS app ID:** `com.venapp.app`

## Verified current state

- Flutter 3.47.9 stable and Dart 3.13.7 are installed.
- `firebase_core` 5.1.0 and `firebase_messaging` 17.0.1 are present. `firebase_auth` is not present in the Flutter manifest or lockfile.
- Firebase initialization currently lives in the notification service. The existing Django login/register/logout flow remains the app's account-session flow; it stores a Django REST Framework token with Flutter secure storage.
- Android and iOS Firebase client configuration identify the same project and `com.venapp.app`. These files do not establish which authentication providers are enabled in Firebase Console.
- Django already exposes `POST /api/firebase/link/`. It requires an authenticated Django user and verifies the Firebase ID token server-side with revocation checking, verified email, an email match, and duplicate-link protection.
- Django remains authoritative for user IDs, roles, permissions, profiles, and business data.

## Compatibility and Spark billing check

The official pub.dev package metadata for `firebase_auth` 7.0.1 (published
2026-10-23) declares Dart `^3.6.0`, Flutter `>=3.16.0`, and
`firebase_core ^5.1.0`; those constraints are compatible with the installed
SDK and resolved core dependency. No package was added.

The official Firebase pricing-plan documentation lists Authentication
(most options) as a no-cost Firebase product and Authentication by phone as
a paid-tier product. Email/password is the requested provider, not phone
authentication. The documented information does not require enabling Blaze
for this flow. No billing account or paid resource was created or changed.

Sources:

- [Firebase Auth for Flutter](https://firebase.google.com/docs/auth/flutter/start)
- [Firebase email/password authentication](https://firebase.google.com/docs/auth/flutter/password-auth)
- [Firebase pricing plans](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans)
- [firebase_auth package metadata](https://pub.dev/packages/firebase_auth)

## Exact blocker

This environment has no Firebase CLI, no shared Firebase Console session,
and no local Firebase-related credential environment variables. The
Firebase Console setting for Email/Password sign-in therefore could not be
verified. The local process also does not have the deployment-side
`FIREBASE_PROJECT_ID` and `FIREBASE_SERVICE_ACCOUNT_JSON` values used by the
Django Firebase Admin verifier; their values must remain private and were
not requested or printed. The Render configuration declares these as
external secrets, but this workspace cannot confirm that the preview
service has them configured or that they point to the identified project.

Without authorized confirmation of provider configuration and server-side
verification credentials, an end-to-end account-link flow cannot be safely
enabled or verified. Per the task instructions, implementation stopped
before adding the Firebase Auth dependency, changing the sign-in flow, or
creating/linking any account.

To unblock, an authorized project administrator should confirm in Firebase
Console that Email/Password is enabled for `ven-app-eefd2` and verify the
email verification and password-reset templates. An authorized Render
operator should confirm that the preview service has the existing Firebase
Admin secrets configured for the same project. Do not send secret values in
chat.

## Feature status

| Feature | Status | Notes |
|---|---|---|
| Firebase initialization for notifications | IMPLEMENTED | Existing initialization remains in `NotificationService`; no change made. |
| Firebase Auth client dependency and initialization | BLOCKED | Dependency is compatible but not added while Console provider configuration remains unverified. |
| Email/password sign-in | NOT_IMPLEMENTED | Existing login continues to use Django username/password. |
| Firebase-backed registration | NOT_IMPLEMENTED | Existing Django registration remains unchanged; no Firebase account is created. |
| Email verification | NOT_IMPLEMENTED | Provider and email action configuration were not verified. |
| Password reset | NOT_IMPLEMENTED | Provider and email action configuration were not verified. |
| Firebase sign-out, token refresh, auth restoration | NOT_IMPLEMENTED | Existing DRF token storage/session behavior remains unchanged. |
| Django account linking from Flutter | BLOCKED | Existing Django endpoint is present, but no Firebase ID token can be safely obtained or verified end-to-end in this environment. |
| Account conflict and retry UI | NOT_IMPLEMENTED | Existing UI and navigation were left unchanged. |
| Firebase Emulator verification | NOT_IMPLEMENTED | Emulator Suite is not configured or installed here. |
| Live Firebase verification | BLOCKED | No Console session or usable project credentials/device test was available. |

No Flutter/Django application source, dependency manifest, Firebase
configuration, identifiers, signing configuration, production data, or
billing settings were changed in this attempt.
