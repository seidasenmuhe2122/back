# VEN APP — Google Play Data Safety Worksheet

**Status:** Evidence worksheet only; not a completed Play Console declaration.
**Audit date (local):** 2026-11-05

Google Play makes the developer responsible for complete and accurate answers, including data handled by SDKs. Items marked **UNKNOWN** or **OWNER CONFIRMATION REQUIRED** must not be converted to “not collected” or “not shared” without evidence from the exact release artifact, SDK providers, Firebase configuration and business practices.

## Observed data inventory

| Data / candidate Play data type | Evidence and purpose in app code | Where it is stored or sent | Retention / deletion evidence | Play answer |
|---|---|---|---|---|
| Email address; authentication info (password) | Customer registration, sign-in and password-reset flows were removed. Firebase email/password sign-in remains only in the protected Admin Login; password is passed to Firebase Auth and no app-written password persistence was found. | Firebase Authentication for provisioned admins. | No customer account deletion flow remains. Admin account provisioning, retention and deletion are outside this client implementation and **UNKNOWN**. | Admin-only processing remains in source. Required Play disclosure classification and admin-account deletion treatment: **OWNER CONFIRMATION REQUIRED**. |
| User ID (Firebase UID), admin role and email/display name | Firebase Admin Login checks the authenticated user's token role and reads `adminRoles/{uid}`. No customer profile creation/display remains in the app. | Firebase Authentication and Firestore `adminRoles/{uid}`. Legacy `users`/profile data structures remain in rules/back-end code but are not used by current customer flows. | No admin account deletion flow is exposed. Provider-side retention and account provisioning/deletion are **UNKNOWN**. | Admin-only processing remains. Do not treat all legacy customer records as current app collection; owner must confirm how admin accounts are declared. |
| Bookmarks (article ID, title, summary, category and saved timestamp) | Users save and remove articles; current `BookmarkService` uses SharedPreferences only and never selects a Firebase path. | On device only (`saved_articles`). Existing Firestore bookmark data, if any, is not read by this release source. | No in-app cloud migration or deletion is performed. Local data persists until removed by the user/device app-data clearing. | **Local storage verified; not sent to Firebase by current code.** Play classification still needs owner confirmation. |
| Feedback (name, email, category, free-text message, UID, status, timestamp) | Customer feedback form and submission service were removed. Admin review of existing Firestore feedback records remains; no current customer submission surface was found. | Existing records may remain in Firestore or a legacy API; current customer app code does not submit them. | No customer deletion/retention flow is exposed by this app version. Existing data retention is **UNKNOWN**. | No current customer submission evidenced. Confirm legacy data and the admin-only review flow with the owner. |
| FCM registration/installation identifier | Firebase Messaging dependency/runtime, token registration and notification UI were removed. | No current app FCM path found. Other Firebase SDK processing may still occur; verify exact final artifact/provider disclosures. | No FCM token deletion is performed by current app code; old device records may remain in Firebase. | **No current app-side FCM collection found.** Confirm legacy records and any backend-only delivery behavior. |
| Notification preferences and notification history | Customer preference/history UI and client service were removed. | No current app client reads/writes `notificationPreferences` or `notificationHistory`; repository rules and backend functions still contain legacy paths. | Existing records may remain; no current app cleanup path is present. Retention is **UNKNOWN**. | No current customer collection evidenced; confirm legacy backend processing. |
| App activity/read history | Recent article IDs, titles, summaries, timestamps and estimated read time are kept locally (up to six). Search/category-specific article cache keys and article summaries are also stored locally. | SharedPreferences on device; no upload of this local reading-history record was found in reviewed code. | Reading-history list is size-capped, not time-expired; no clear-history or account-deletion cleanup was found. Article-cache cleanup/expiry was not established. | Candidate “app activity”: **local storage verified**; whether it is collected for Play purposes or linked to an account: **OWNER CONFIRMATION REQUIRED**. |
| Cached profile | Customer profile cache code was removed. | No current app profile cache identified. | Not applicable to current client flow; verify no stale app data from prior installs is still present. | No current profile cache path found. |
| Authentication token | Firebase Auth manages the retained admin session; `flutter_secure_storage` stores the legacy admin API token under `admin_auth_token`. | Firebase Auth and, for legacy admin API mode, on-device secure storage. | Admin logout removes the local API token; Firebase sign-out ends the local Firebase session. Provider session retention is not independently verified. | Admin-only authentication information remains. |
| Language, text size and other local preferences | Language/font settings use SharedPreferences. | On device. | No full device/app-data retention schedule found; user may remove app data. | **Local storage verified.** |
| Article text, category data and remote image requests | The client fetches published content and image URLs dynamically; it also caches summaries and/or content locally. | Firebase Firestore in configured Firebase news mode; legacy API paths remain in code. Image URLs are loaded over the network from the content-supplied host. | Content/cache retention depends on remote content and local cache; no comprehensive client expiry found. | Not ordinarily personal data by intent; network requests expose technical metadata to providers/hosts. **Provider details UNKNOWN**. |
| Ad/consent data, advertising ID, ad interactions | Google Mobile Ads SDK and UMP consent APIs are integrated. Ads can be gated on in release by build defines, consent and remote settings; final release settings are unknown. Release source removes AD_ID/ad-services permissions, but packaged manifest and SDK runtime behavior were not verified. | Potential Google Mobile Ads/consent services if enabled. | Consent and provider retention are SDK/config dependent; not verified. | **UNKNOWN / OWNER CONFIRMATION REQUIRED**. Do not declare no advertising data until the exact release is checked. |
| Device/app/diagnostics metadata | Firebase Auth/Firestore, App Check (Play Integrity on Android in release), Google Mobile Ads/UMP and other native SDKs are present. Messaging/local-notification dependencies were removed. No direct Analytics or Crashlytics integration was found. | SDK provider handling depends on each SDK and configuration. | Not established by source-only review. | **UNKNOWN / OWNER CONFIRMATION REQUIRED**. |
| Data submitted through external sharing or opened pages | User-initiated sharing opens third-party share destinations; the privacy-policy link opens in an external browser. | Selected destination/browser and its provider. | Determined by user action and recipient/provider. | Confirm any app-controlled tracking parameters or third-party disclosures; not independently tested. |

## Local data stores found

| Store | Keys / examples | Sensitivity and cleanup evidence |
|---|---|---|
| `flutter_secure_storage` | `admin_auth_token` for legacy protected admin API mode | Admin token is deleted on logout; native secure-storage implementation/configuration was not inspected at runtime. |
| SharedPreferences | `saved_articles`; `recently_read_articles`; article cache entries; locale/font state | Bookmarks, reading history and article cache have no comprehensive expiry/clear policy in reviewed code. |
| Firebase native SDK storage | Protected admin Auth session, Firestore cache, App Check state | SDK defaults and exact release behavior must be confirmed from provider documentation/runtime. No claim that all local SDK stores are encrypted or cleared by the app. |

## Data flows and processing purposes evidenced by code

1. **Protected administration:** provisioned administrators authenticate with Firebase Auth; the app checks role claims and reads `adminRoles/{uid}`. No customer registration/profile flow remains.
2. **Reading features:** articles/categories are fetched from Firebase Firestore in configured production mode. Bookmarks, reading history, font size and language preferences remain on-device.
3. **Feedback:** no current customer feedback form/submission flow remains. The admin interface can review legacy records; server-side retention is unknown.
4. **Notifications:** no current FCM dependency or customer notification UI/runtime remains. Legacy backend functions and Firestore records were not modified.
5. **Advertising:** AdMob/UMP APIs and banner/native placements are present, but release activation and data handling are not verified.
6. **External destinations:** when users choose sharing or policy links, URLs are handed to external apps/browser. The destination's own collection practices are outside this source review. No app-authored WebView screen was found, but `google_mobile_ads` brings in `webview_flutter` transitively and the generated Android registrant registers it; assess the ad SDK's WebView behavior as part of SDK review.
7. **Images:** article image URLs are remote and dynamic. Admin content tooling uses image picking for upload; destination/storage practices need confirmation.

## Security and retention evidence

- The app uses Firebase SDKs and HTTPS-configured web/API URLs in release configuration. Firebase SDK transport encryption and the exact endpoints are not independently packet-tested.
- `flutter_secure_storage` is used for the legacy admin API token. SharedPreferences is used for bookmarks and activity/preferences; no at-rest encryption for those app-written records was established.
- `firebase_app_check` is activated for release Android with Play Integrity and release iOS with App Attest/DeviceCheck fallback in source.
- Repository `firestore.rules` contains per-user access rules and restricts writes/deletes for known paths. Deployment status, Firebase project rule version and production access checks were not verified.
- No client-side account/data retention schedule, Firebase/Google retention settings, backup deletion period, feedback retention policy, or ads-provider data-retention settings were established.
- Do not state that customer account deletion is complete: no customer account/deletion flow is present in the current app. Admin-account deletion and legacy customer records require owner/provider confirmation.

## Play Console fields still UNKNOWN

Complete only after reviewing the exact release and provider materials:

- Whether data is collected or shared for each Google Play data type, including SDK collection; whether each transfer is to a service provider or another third party.
- Whether data is processed ephemerally; purposes; optionality; account linkage; retention/deletion durations; whether users can request other data deletion.
- Whether data is encrypted in transit **and** at rest for every relevant flow/store, and whether users can request deletion.
- Advertising identifiers, ad personalization, consent behavior, ad network/provider data and any child/unknown-age handling.
- Data handled by Firebase Auth (admin only), Firestore, App Check, Google Mobile Ads/UMP and any transitive native SDKs in the packaged AAB. Reconfirm that FCM is absent from the final dependency graph.
- Data controller contact details, the actual public privacy URL and whether admin-only account access triggers account-deletion requirements.

### Preliminary candidate categories — not approved declarations

Review Google Play's current taxonomy for at least: admin authentication information/user IDs, local app activity/bookmarks, advertising/consent data, app interactions/diagnostics (only if SDK evidence confirms), and any additional data types discovered in the final SDK manifest. Final “collected”, “shared”, “optional”, purpose and security answers remain **OWNER CONFIRMATION REQUIRED**.
