# VEN APP Production Release Report

**Verification date:** 2026-11-01  
**Workspace:** `C:\ven-app`  
**Mobile package:** `flutter_integration`  
**Status:** **Not release-ready**

## Scope and architecture

The workspace contains a Django/DRF backend (`accounts`, `news`, `myapp`) and a Flutter client in `flutter_integration`. The mobile app uses HTTP services for articles, authentication, feedback, and system settings; secure storage for the DRF token; and shared preferences for local reading data and preferences. Android and iOS project scaffolding is present.

The requested mobile identity is **VEN APP** (`com.venapp.app` on Android and iOS). Native labels, Flutter app title, and iOS Runner bundle settings have been updated to these values. The iOS bundle change from the prior source ID `com.digitaltech.app` still needs confirmation against the owner's App Store Connect record and signing profile before distribution.

## Features found

- Article feed, category selection, search, article detail, article cache, and offline fallback.
- Bookmarks and reading history stored locally.
- Login and registration UI, DRF token storage, profile API method, and feedback submission.
- English and Amharic localization, reading-size setting, sharing, deep links, text-to-speech, review prompts, and update checks.
- Consent-gated AdMob placements and backend-provided policy/settings content.
- FCM client/server source integration: authenticated device tokens, notification preferences/history/read state, admin delivery actions, and logout/account-switch cleanup. This source is not equivalent to verified production delivery.
- Django endpoints for articles, categories, authentication, feedback, settings, and other administrative features.

This is a source inventory, not proof of end-to-end behavior on a device.

## Firebase free-plan and billing boundary

The deployment target starts on Spark where applicable. A transition to Blaze is permissible only when the owner explicitly enables billing; no billing-plan change or new Firebase product/resource was enabled here. The only Firebase runtime source integration already present is FCM. This workspace cannot inspect the Firebase Console or retrieve the current official pricing/limits pages, so current Spark quotas and product eligibility have **not** been independently verified here. No quota numbers or claim of current Spark eligibility should be inferred from this report.

| Service | Current decision | Reason / status |
|---|---|---|
| Firebase Cloud Messaging | Existing-project integration is implemented in source only. | Django sends with Firebase Admin; Flutter manages tokens. No live credentials, matching client configurations, or device delivery have been verified. No paid notification provider or Cloud Function was introduced. |
| Firebase Authentication | Partial backend identity link only. | Django/DRF remains the current login/session authority; Firebase Auth client flow and recovery remain unimplemented. |
| Cloud Firestore | Not used. | Django and its existing production database remain authoritative; notification history, preferences, and device tokens are stored there. Firestore is not needed for this design. |
| Firebase Analytics | Not integrated. | Existing Django analytics are present. Firebase collection is not enabled without a privacy/consent decision and verified project configuration. |
| Crashlytics | Not integrated. | No crash-reporting collection is enabled; compatible Flutter validation, matching client configuration, and privacy review remain prerequisites. |
| Remote Config | Not integrated. | The app already obtains settings and version data from Django. A second remote configuration source is unnecessary for current behavior. |
| App Check | Not integrated or enforced. | Current provider requirements and cost/quota conditions could not be verified; it would not replace Django authentication or authorization. |
| Cloud Functions, Firebase Storage, and other optional products | Not added. | No such resource is required by the current FCM architecture. Do not enable a product or upgrade the plan as part of this work. Its current plan eligibility was not verified. |

This is a conservative implementation boundary, not a claim that every omitted service is unavailable on Spark. Before enabling any optional service, verify its current terms in the existing Firebase project and confirm that it introduces no billing, quota overage, or plan upgrade. The service-account value remains a Render-managed secret; the live Render setting cannot be inspected here.

## Work and verification completed

- Verified the existing logout flow: the authenticated DRF token is deleted server-side, successful login rotates the user's token, and Flutter clears its secure-storage token even when server revocation fails.
- Corrected the Django logout regression tests to send authorization headers using Django's test client and to expect DRF's actual unauthenticated response for `/api/me/`.
- Installed the checked-in Python requirements into an isolated, ignored `.venv`.
- Django system checks pass. The full backend suite passed **121 tests** in 237.331 seconds on 2026-11-01, including 11 new Firebase identity-link regressions.
- Audited the Flutter project and user-provided root Firebase configs. Both identify project `ven-app-eefd2` and register `com.venapp.app`; copies are now wired into the Android app and iOS Runner resources. Original root files were left untouched. Native config identity and XML/JSON structure were checked, but Firebase initialization/builds are not runtime-verified because Flutter dependencies cannot resolve with the installed SDK.
- `render.yaml` now declares `FIREBASE_PROJECT_ID` and a Render-supplied `FIREBASE_SERVICE_ACCOUNT_JSON` secret without a value. The live secret configuration cannot be verified here; no secret values were read.
- Implemented Django Firebase Admin delivery and Flutter FCM lifecycle source. Admin actions use actual provider results and do not mark unsent records as delivered. Automated backend tests mock Firebase; no real delivery has been verified.

## Important findings and remaining work

### Backend/API

- The configured base URL is `https://ven-app.onrender.com`. During verification, GET requests to `/`, `/healthz`, `/api/`, `/api/articles/`, `/api/login/`, and `/api/me/` returned **HTTP 404**. The checked-in Django URL configuration defines the root page, `/healthz/`, and `/api/` routes. This is not explained by an API prefix or trailing-slash change; the live host is not serving the routes in this checkout. The evidence is consistent with a wrong Render service/domain or stale/failed deployment, but does not distinguish those causes. Do not change the app base URL without the owner confirming the actual deployment.
- The mobile client requests `/api/settings/1/`. This endpoint is intentionally public and read-only; the existing serializer removes operational ad settings for non-staff clients.
- The backend creates `PushNotification` records when articles are created and now includes Firebase Admin delivery, device registration, recipient preference/topic filtering, delivery logs, notification receipts/history, read state, invalid-token cleanup, and retry-aware duplicate claims.
- The existing logout endpoint revokes the authenticated DRF token, and login replaces a previous token so it cannot be reused. Server logout failures clear local credentials and are surfaced to the user. This does not prove behavior against the currently 404 production host.
- Account deletion, email verification, and password reset/change are not implemented in the inspected mobile/API flows.

### Notifications

Push delivery is **implemented in source but not verified against Firebase or real devices**. Flutter now includes FCM initialization, permissions, token registration/refresh, secure token persistence, foreground local presentation, background and terminated-state tap handling, an Android channel, article navigation, history/read state, and notification preferences. Django includes Firebase Admin delivery, device registration/reassignment/removal, recipient filtering, preference/topic handling, delivery records, retry-aware duplicate claims, history/read APIs, and invalid-token cleanup. Mocked backend tests pass, but no real provider send occurred. See [NOTIFICATION_TEST_REPORT.md](./NOTIFICATION_TEST_REPORT.md).

The supplied project ID `ven-app-eefd2` and both client configurations match the requested `com.venapp.app` identity and are wired into the native targets. The iOS bundle ID was changed from `com.digitaltech.app` as explicitly requested, but App Store Connect registration and signing were not verifiable here. Flutter still authenticates through Django REST; Firebase Authentication and App Check are not configured. The live Render secret and Firebase Console/APNs configuration remain unverified. Django Admin send actions attempt Firebase Admin delivery and report provider responses; delivery fields are read-only.

`render.yaml` declares the existing project ID and a Render-provided `FIREBASE_SERVICE_ACCOUNT_JSON` secret without a value. The live secret and Firebase Console/APNs setup remain unverified. No Admin credentials were printed or committed. See [FIREBASE_PRODUCTION_ARCHITECTURE_REPORT.md](./FIREBASE_PRODUCTION_ARCHITECTURE_REPORT.md) for the complete migration inventory and unimplemented services.

### Security and privacy

A focused security review found **no confirmed exploitable vulnerability** in the reviewed mobile/API surfaces. The public settings response still applies the existing non-staff field filtering.

Store privacy declarations cannot be completed from source inspection alone. Confirm the production backend's data collection and retention, advertising SDK behavior, and final merged platform permissions, then publish an owner-approved privacy policy.

### Platform and release configuration

- Android Gradle configuration declares application ID `com.venapp.app`, min SDK 24, compile/target SDK 36, and Java 17 source/target compatibility.
- The active official Flutter executable is `C:\flutter\bin\flutter.bat`, Flutter 3.19.0 with Dart 3.3.0. The project's declared Dart constraint is `>=3.13.0 <4.0.0`; `flutter pub get` was rerun from `flutter_integration` and fails on that constraint.
- The constraint in `pubspec.yaml` is the minimum configured by this project, not a separately established minimum for every transitive package. Confirm that boundary by resolving the committed lockfile with an official Dart 3.13+ SDK once installed.
- Official Flutter 3.47.9 stable (Dart 3.13.7) was identified, but its approximately 1.85 GB archive transfer was stopped after a very low transfer rate. `flutter upgrade` also failed while fetching GitHub. No SDK upgrade was installed; the active executable remains Flutter 3.19.0.
- `flutter doctor -v` reports Android SDK 33.0.2 (below compile/target SDK 36), JDK 27 (the project targets Java 17), no Android Studio, and no connected physical Android device.
- Flutter dependency resolution did not complete. Flutter analysis and tests were therefore not run; no Flutter pass is claimed.
- No Android AAB/APK was generated. Release signing material and a production AdMob application ID are absent, in addition to the SDK/JDK mismatches.
- This Windows environment has no Xcode/macOS toolchain. No iOS archive or IPA was built.
- User-provided Android/iOS Firebase files at the repository root match the existing Firebase project and requested `com.venapp.app` ID. Copies are wired into the native targets; original root files remain untouched. No `firebase_options.dart` is used because native configuration is wired directly.
- `render.yaml` contains only the Firebase project ID and secret-variable name; the actual secret value is not available for verification. No Firebase service-account credential file exists in the repository. No private credential values were printed or committed.

## Validation record

| Check | Result |
|---|---|
| `flutter --version`, `dart --version` | Executed; active versions are Flutter 3.19.0 / Dart 3.3.0, below the project's declared Dart minimum. |
| `flutter doctor -v` | Executed; Android SDK 33.0.2, JDK 27, missing Android Studio, and no connected Android device reported. |
| `flutter pub get` | Failed: Dart 3.3.0 does not satisfy `>=3.13.0 <4.0.0`. |
| Flutter SDK upgrade | Not completed: Git fetch failed; official archive download was stopped and no SDK files were activated. |
| `flutter analyze` | Executed; dependency resolution failed because active Dart is below the project's constraint. |
| `flutter test` | Executed; dependency resolution failed because active Dart is below the project's constraint. |
| `flutter clean` | Passed; tracked generated Flutter metadata removed by the command was restored afterward. |
| `python manage.py check` | Passed: no issues identified. |
| `python manage.py test` | Passed: 121 tests in 237.331 seconds; Django system check also reported no issues. |
| Firebase/authentication regressions | Passed: prior 28 notification/auth regressions plus 11 new Firebase UID-link tests in the full 121-test suite. |
| `python manage.py makemigrations --check --dry-run` | Passed: no model changes missing from migrations, including the additive Firebase UID migration. |
| Production API probes | GET `/`, `/healthz`, `/api/`, `/api/articles/`, `/api/login/`, and `/api/me/` on `https://ven-app.onrender.com` each returned HTTP 404. |
| Android AAB/APK | Not built; toolchain, signing, and production AdMob configuration are incomplete. |
| iOS IPA/archive | Not built; macOS/Xcode and Apple signing are unavailable. |
| Push delivery/device tests | Backend mocked tests passed; live Firebase credentials, matching platform configs, APNs verification, and physical-device tests are unavailable. |
| Firebase Spark quotas/product eligibility | Not verified: official pricing/limits pages could not be retrieved and Firebase Console access is unavailable. No additional product was enabled and no billing upgrade was made. |

No artifact path is reported because no release artifact was generated.

## Owner-provided items required

1. Confirm the iOS bundle ID `com.venapp.app` against the App Store Connect record and signing profile; the requested identity is configured in source.
2. Verify the Render service/domain and deploy the checked-in Django application; confirm the health check and API routes on the live host.
3. Install/activate official Flutter with Dart 3.13 or newer, Android SDK 36, and a supported JDK 17; rerun Flutter dependency resolution, analysis, and tests.
4. Provide production Android signing material securely and production AdMob identifiers, if ads remain enabled.
5. Verify the existing Firebase app registrations for Android/iOS `com.venapp.app`; do not replace the Firebase project. Confirm the iOS bundle ID matches the intended App Store Connect record.
6. Configure `FIREBASE_SERVICE_ACCOUNT_JSON` in the Render secret store and verify the iOS app registration/APNs configuration in the existing Firebase Console before enabling or claiming production delivery.
7. Provide the privacy-policy URL, support contact, company/legal details required by stores, screenshots, and owner-approved store content.
8. Use a macOS/Xcode environment and Apple signing/provisioning access for an iOS release.

## Release decision

**Do not submit or represent this build as production-ready.** First resolve the API deployment and Flutter/Android toolchain blockers, provide matching Firebase configs and verify Render credentials, build on supported Android/iOS release environments, and complete real-device and store-console validation.
