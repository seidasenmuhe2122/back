# Release Configuration

This document records the current project configuration and the owner-supplied values required for a release. Do not commit credentials, private keys, or signing secrets.

> **Superseded snapshot:** Later Flutter/Firebase changes made several
> architecture, API, and release-command details below obsolete. In
> particular, do not treat Django/Render as a production fallback for release
> builds. The current Firebase-first release state, verification evidence, and
> blockers are documented in
> [`VEN_APP_PLAY_STORE_RELEASE_REPORT.md`](./VEN_APP_PLAY_STORE_RELEASE_REPORT.md)
> and [`play_store_release/`](./play_store_release/).

## Current project values

| Setting | Current source value |
|---|---|
| Flutter package | `royal_pro_flutter` |
| App label in platform source | `VEN APP` |
| Requested brief name | `VEN APP` |
| Android application ID / namespace | `com.venapp.app` |
| Android min / compile / target SDK | 24 / 36 / 36 |
| Android Java source/target | 17 |
| iOS bundle identifier | `com.venapp.app` |
| Version/build | `1.0.0+1` |
| Dart SDK constraint | `>=3.13.0 <4.0.0` |
| Default API URL | `https://ven-app.onrender.com` (GET `/`, `/healthz`, `/api/`, `/api/articles/`, `/api/login/`, `/api/me/` returned 404 during verification) |

## API endpoint

Use the owner-confirmed HTTPS base URL in `API_BASE_URL`; do not embed credentials or rely on loopback addresses.

```powershell
flutter run --dart-define=API_BASE_URL=https://YOUR_CONFIRMED_API_HOST
```

An earlier verification recorded HTTP 404 responses from the configured Render host for Django routes. Render is preview-only; do not make it the production API. Select and verify an owner-approved Django host and HTTPS API domain before setting `API_BASE_URL`. Recheck `/api/articles/`, `/api/categories/`, `/api/settings/1/`, authentication, and feedback against an approved non-production environment before release.

## Android

The Android release Gradle configuration requires a non-debug signing key and a production `ADMOB_APP_ID`.

1. Create `android\key.properties` locally with `storeFile`, `storePassword`, `keyAlias`, and `keyPassword`. Store the referenced keystore securely and keep both files out of source control.
2. Set `ORG_GRADLE_PROJECT_ADMOB_APP_ID` to the real Android AdMob application ID if ads are enabled.
3. Flutter Doctor verified Android SDK 36.0.0, Build Tools 36.0.0, and Microsoft JDK 17.0.21 in this workspace.
4. Flutter Doctor verified Flutter 3.47.9 / Dart 3.13.7, satisfying the project's declared SDK constraint. The existing debug APK was inspected and reports application ID `com.venapp.app` and label `VEN APP`. A physical Android device/emulator is not connected. Release prerequisites remain owner-supplied; then run:

```powershell
$env:ORG_GRADLE_PROJECT_ADMOB_APP_ID = "YOUR_PRODUCTION_ADMOB_APP_ID"
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release --dart-define=API_BASE_URL=https://YOUR_CONFIRMED_API_HOST
Remove-Item Env:ORG_GRADLE_PROJECT_ADMOB_APP_ID
```

No release AAB or release APK has been produced. Confirm the final package ID, signing certificate fingerprint, production API domain, and Android App Links association file with the app owner before relying on verified links.

## iOS

The project expects an ignored local `ios\Flutter\AdMob.xcconfig` containing the production `ADMOB_APPLICATION_ID` when ads are enabled. iOS release builds require macOS, Xcode, CocoaPods, Apple signing access, and provisioning for the confirmed bundle ID. No IPA/archive was produced on this Windows machine.

## Push notifications

The owner identified the existing Firebase project as `ven-app-eefd2`. The user-provided `google-services.json` and `GoogleService-Info.plist` at the repository root match that project and the requested Android/iOS ID `com.venapp.app`; copies are wired into `android\app` and the iOS Runner resources. The root files remain unchanged. The iOS bundle ID changed from the previous source value `com.digitaltech.app` per the explicit request. Confirm the new ID against App Store Connect and provisioning before distribution.

Flutter FCM client lifecycle source and Django Firebase Admin delivery, device registration, history/read state, preferences, and token cleanup are implemented. An additive Django Firebase UID link endpoint and nullable unique UID field are also implemented; client-side Firebase Auth login/recovery remains outstanding. The Android Google Services plugin and matching config are present. The iOS Runner target includes the matching plist, remote-notification mode, Push capability, and APNs entitlements; Apple provisioning/APNs setup and Xcode verification remain. `render.yaml` declares `FIREBASE_PROJECT_ID=ven-app-eefd2` and a Render-managed secret variable `FIREBASE_SERVICE_ACCOUNT_JSON` with no value in source. Verify the secret in the live service without displaying it. Mocked backend tests pass, but no real Firebase send/device delivery is verified.

## Firebase plan and billing controls

No Firebase plan change or Cloud resource was provisioned. Django/DRF remains authoritative for existing login, roles, permissions, and business data. FCM client/server source integration and an opt-in Firebase UID-link pilot exist; the pilot is disabled in release builds. The Flutter project has no Firestore or Storage SDK/repository. Checked-in Firestore rules deny writes and unmatched documents; Storage rules deny all access. These local rules do not prove deployed Firebase Console state. Analytics, Crashlytics, Remote Config, and App Check are not integrated.

The official Firebase pricing pages were reviewed on 2026-11-03. They list FCM as no-cost, Firebase Authentication options as quota/product dependent, and quota-limited Spark usage for Firestore, Hosting, and some Cloud Storage configurations. Spark quotas may shut off a product for the rest of the billing cycle when exceeded. Exact project billing plan, enabled providers, Storage bucket region/eligibility, deployed rules, and service-account IAM remain unverified in the Console. Do not enable Storage, Cloud Functions, Cloud Run, or any billing-linked service as part of this task; no Firebase service is configured here as durable production media storage. Firebase Hosting serves static content and cannot execute this Django backend. Any transition to Blaze requires explicit owner approval and is outside this project scope.

`render.yaml` uses `plan: free` and declares `FIREBASE_PROJECT_ID` plus a secret variable `FIREBASE_SERVICE_ACCOUNT_JSON` with `sync: false`. This documents the expected environment-variable names only; it does not prove that the production Render secret exists or that the Firebase Admin SDK can authenticate in the deployed service. Verify the variable is configured without displaying, logging, or committing its value.

Official references for owner verification:

- [Firebase pricing](https://firebase.google.com/pricing) and [Firebase pricing plans](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans)
- [Cloud Messaging](https://firebase.google.com/docs/cloud-messaging)
- [Authentication limits](https://firebase.google.com/docs/auth/limits)
- [Firestore quotas](https://firebase.google.com/docs/firestore/quotas)
- [App Check providers](https://firebase.google.com/docs/app-check/flutter/default-providers)
- [Analytics](https://firebase.google.com/docs/analytics) / [Crashlytics](https://firebase.google.com/docs/crashlytics) / [Remote Config](https://firebase.google.com/docs/remote-config)

Flutter automated verification is available with the current SDK. Release readiness still requires a verified production API, owner-provided signing and ad configuration, Firebase Console/APNs checks, and physical-device testing. Full analysis currently exits nonzero only for info-level deprecation/style diagnostics; do not suppress them or treat that as a release sign-off.

## Store and legal configuration

The owner must supply the final app name/brand, privacy-policy URL, support contact, company/legal information required by store accounts, production ad identifiers, screenshots, and any required Data safety/App Privacy answers. Do not replace these with fabricated placeholders in a submitted listing.
