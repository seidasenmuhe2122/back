# Notification Test Report

**Verification date:** 2026-11-01  
**Result:** **FCM source integration and native client-config wiring are present, but live delivery and device behavior have not been verified.**

## Firebase project audit

| Item | Audit result |
|---|---|
| Firebase project ID | User supplied `ven-app-eefd2`; it matches the project ID in the root Android config. |
| Android Firebase configuration | The user-provided root `google-services.json` identifies `ven-app-eefd2` and registers `com.venapp.app`; a copy is now wired into the Android app. The original root file was not modified. |
| iOS Firebase configuration | The user-provided root `GoogleService-Info.plist` identifies `ven-app-eefd2` and registers `com.venapp.app`; a copy is included in Runner resources. The original root file was not modified. |
| FlutterFire | `firebase_core`, `firebase_messaging`, and local-notification dependencies and lifecycle code are present. Firebase uses native platform configuration; no generated `firebase_options.dart` is present. |
| Firebase Authentication | Flutter sign-in is still Django REST Framework. An additive Django UID-link endpoint now verifies a revoked/invalid Firebase token and requires a matching verified email; Firebase Auth client sign-in/recovery is not yet integrated. |
| Firebase App Check | No dependency, initialization, or enforcement configuration found. |
| Firebase Analytics / Crashlytics / Remote Config | Not integrated. Existing Django analytics and settings/version endpoints remain in use; telemetry collection is not enabled without privacy review and verified platform configuration. |
| Django Firebase Admin | Firebase Admin SDK sender, device-token APIs, preferences, notification receipts/history, delivery records, duplicate-send claims, and unregistered-token cleanup are implemented. |
| Render production configuration | `render.yaml` declares `FIREBASE_PROJECT_ID=ven-app-eefd2` and a Render-supplied `FIREBASE_SERVICE_ACCOUNT_JSON` secret without a committed value. The live Render dashboard is inaccessible; actual secret setup and production delivery are **unverified**. No secret values were read or printed. |
| Firebase Console/APNs | The user reports existing credentials/APNs configuration. Console registrations, FCM enablement, and APNs configuration could not be independently inspected or tested. |
| Native config validation | Android JSON/iOS plist parse and identify the same project and requested app IDs; copied files match their root originals. Runtime Firebase initialization, Xcode build, and Android build remain unverified. |

Android and iOS are now configured for the requested `com.venapp.app` identity. The iOS bundle change from `com.digitaltech.app` requires confirmation against the actual App Store Connect app and signing profile before distribution. The client files are wired, but Console registrations, APNs setup, and real-device delivery remain unverified.

## Status by verification level

| Level | Status | Evidence |
|---|---|---|
| Implemented | Yes, source only | Flutter permission/token lifecycle, refresh sync, foreground/background/terminated tap handling, local foreground presentation, channel, history/read state, category preferences, logout cleanup, and account-switch registration are wired. Django Admin uses Firebase Admin for actual sends; server stores delivery/history and removes provider-unregistered tokens. |
| Unit-tested | Backend only | Mocked Django tests cover targeted-user isolation, opt-outs, invalid-token cleanup, duplicate-send claims, and Firebase UID linking with revocation checks/email ownership. Flutter tests/analyzer did not run because active Dart is too old. |
| Backend-tested | Yes | Django `check` and migration check passed; the full backend suite passed 121 tests in 237.331 seconds on 2026-11-01, including 11 Firebase UID-link regression tests. Firebase ID-token checks are mocked. |
| Real-device-tested | No | No FCM sends were made to Android or iOS devices. |
| Blocked by external configuration | Yes | Live Render secret, Firebase Console/APNs setup, and physical-device verification cannot be verified here. |

## Spark plan and explicit Blaze-consent scope

No Firebase plan change, paid provider, Cloud Function, Firestore database, or Firebase Storage dependency was introduced. A future transition to Blaze requires the owner to explicitly enable billing; none was enabled here. Firebase official pricing/limits pages could not be retrieved during this work and Firebase Console access is unavailable; therefore **current Spark quotas and each optional product's plan eligibility are not verified**, and this report makes no quota-number or current-eligibility claim.

| Firebase service | Current use | Decision |
|---|---|---|
| FCM | Client/server source implementation only | Preserve the existing Firebase project; verify project plan terms, enablement, client registrations, and APNs before real delivery. No provider send is claimed. |
| Firebase Auth | Backend UID linking only; no client login | Keep Django/DRF as current authority while implementing the selected just-in-time flow. |
| Firestore | None | Keep notification history, preferences, and device records in Django's database; a second database is not needed. |
| Analytics | None | Existing Django analytics remain; do not enable Firebase collection before consent/privacy and project review. |
| Crashlytics | None | Not enabled; requires compatible Flutter verification, matching platform configuration, and privacy review. |
| Remote Config | None | Django already provides settings/version data, so a second configuration source is unnecessary for current behavior. |
| App Check | None | Not enabled or enforced until provider eligibility/cost is verified; App Check would supplement, not replace, Django auth. |

Omitted services are not being labeled unavailable on Spark: their current plan status was not verified. Before enabling any optional service, confirm its current Firebase terms and that it cannot trigger Firebase billing or a plan upgrade. The Render secret remains an operator-managed deployment setting, not a Firebase client credential.

## Implementation inspection

- Flutter has FCM initialization, permissions, token registration/refresh, secure storage of the registered token, local foreground presentation, background handling, Android channel setup, tap routing, and account logout cleanup. Native project config files are wired, but this source is not runtime-verified because Flutter dependencies cannot resolve.
- Notification history/read state, article/announcement preferences, authenticated API routes, and duplicate-send claims are implemented. No real FCM message has been delivered.
- Android declares `POST_NOTIFICATIONS` and the default channel metadata. iOS background remote-notification mode, Push capability, and environment-specific APNs entitlement are wired in source; matching Firebase plist, Apple provisioning/APNs setup, and Xcode/device verification remain required.
- Django stores receipts and per-device delivery results, sends through Firebase Admin, isolates user-specific recipients, respects opt-outs, and removes `messaging.UnregisteredError` tokens. Delivery code uses mocked provider tests only; actual credentials are unavailable for verification.
- Admin actions attempt actual delivery and report only provider responses; they no longer mark unsent records as sent.
- Logout removes the authenticated DRF token and the currently registered device token server-side, then clears the local DRF and FCM credentials. Successful login rotates the DRF token; token registration reassigns the device to the current account.
- GET probes to the configured production API returned HTTP 404. Flutter dependencies also remain unresolved with the installed SDK.

## Test matrix

| Scenario | Status | Blocker |
|---|---|---|
| Android foreground delivery | Not real-device-tested | Code presents foreground FCM messages as local notifications; compatible app config/device required. |
| Android background delivery | Not real-device-tested | Background handler and Android notification channel are implemented. |
| Android terminated delivery | Not real-device-tested | Initial-message and local-notification launch payload handling are implemented. |
| iOS foreground/background/terminated delivery | Not real-device-tested | Messaging/APNs client code and plist are wired; Xcode signing, APNs verification, and physical device are unavailable. |
| Permission granted/denied | Not real-device-tested | Permission request and denied-state handling are implemented. |
| Token registration/refresh/revocation | Backend-tested with mocks; not device-tested | Authenticated registration, refresh synchronization, logout token deletion, and account reassignment are implemented. |
| Invalid provider token cleanup | Backend-tested with mock | Unregistered-token result deletes the device token without exposing token contents. |
| Logout/account switching | Backend-tested | Logout deletes only the authenticated user's supplied device token and DRF token; registration moves a globally unique FCM token to the newly authenticated account. |
| Duplicate/history/read state | Backend-tested with mocks | Receipt uniqueness, delivery history, read-state route, and active send claims are implemented. |
| Notification tap to article | Source implemented; not runtime-tested | FCM article IDs route to the article screen; notification history marks read before navigation. |
| Provider failure/retry | Backend-tested with mocks | Batch/per-device failures persist sanitized results; sent devices are excluded during retries. |

## Safe real-device test procedure after implementation

1. Verify the existing Firebase registrations for Android and iOS `com.venapp.app`, and confirm the iOS bundle ID matches the intended App Store Connect record. Native config copies are already wired; original root configs are unchanged.
2. Verify both Firebase app registrations, FCM enablement, and the iOS APNs key in the existing Firebase Console.
3. Configure the approved Firebase Admin service-account JSON in Render's secret store as `FIREBASE_SERVICE_ACCOUNT_JSON`, and verify it matches `FIREBASE_PROJECT_ID=ven-app-eefd2`; never paste or log its value.
4. Deploy the backend and apply migrations through Render's existing pre-deploy migration command. Confirm API routes and actual service host before a live send.
5. On physical Android and iOS devices, test permissions, token registration/refresh, foreground/background/terminated delivery, taps, admin announcements, targeted sends, opt-outs, and delivery isolation.
6. Test sign-out, account switching, revoked credentials, invalid provider tokens, and notification history/read behavior on each OS.
7. Record OS/device/app version, notification state, backend request IDs, observed delivery, and delays. Do not claim reliability from a single successful test.

These are instructions for a future configured implementation, not test results. No push delivery or reliability claim is made by this report.
