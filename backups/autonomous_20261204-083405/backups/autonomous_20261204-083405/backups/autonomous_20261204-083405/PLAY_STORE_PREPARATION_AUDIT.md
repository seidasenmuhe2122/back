# VEN APP — Google Play Preparation Audit

**Audit date:** 2026-11-05
**Scope:** Original review was read-only. A later source-only direct-access update removed customer authentication/registration, feedback submission, and customer notification flows. No Play Console access, production Firebase access, deployment, release build, or production-data operation was performed.

## Executive result

**Submission status: BLOCKED.** The previously inspected signed local AAB predates the direct-access source changes and is not a candidate artifact for this source state. The fresh source still needs a release build, artifact verification, install/smoke testing, and upload-key comparison. The public privacy-policy resource is not verified; no customer account-creation/deletion flow is present in the current app, but the owner must confirm whether Play's account-deletion requirements apply to the retained admin-only accounts. Target audience, final ads declaration, SDK data practices, live Firebase configuration and Play account testing eligibility still need owner decisions or console verification.

### Direct-access implementation update

- **VERIFIED in source:** app startup routes directly to article browsing; customer sign-in, registration, password reset, account/profile management, feedback/review actions, and notification history/preferences were removed. Firebase Authentication remains only for protected Admin Login.
- **VERIFIED in source:** bookmarks use device-local SharedPreferences only. Reading history and preferences are also local.
- **VERIFIED in source:** customer FCM code/dependencies, Android notification permission/channel metadata, and iOS remote-notification capability were removed. No Firebase Auth anonymous sign-in was added.
- **VERIFIED in repository rules:** unauthenticated readers can read published news, active categories, tags and `appSettings/public`; write access remains denied. User-scoped account, device, notification and feedback data remain protected by authentication. These are repository rules only; deployed rules were not checked or changed.
- **VERIFIED:** `flutter analyze --no-fatal-infos` found no issues; `flutter test` passed 71 tests; Firebase Auth/Firestore/Storage emulator rules tests passed 15/15 using the locally installed JDK 27. No Firebase deployment or production data operation was performed.

### Findings by status

| Status | Finding |
|---|---|
| **VERIFIED** | The app label is `VEN APP`; Android `applicationId`/namespace and iOS bundle ID are configured as `com.venapp.app`. Source version is `1.0.0+1` (version name `1.0.0`, version code `1`). |
| **VERIFIED** | Android source config uses `compileSdk = 36`, `targetSdk = 36`, and `minSdk = 24`. Google Play's published requirement as of this audit date is API 36 or higher for new apps and updates submitted from 2026-08-31. |
| **VERIFIED** | An existing `build/app/outputs/bundle/release/app-release.aab` was 63,674,217 bytes at inspection. `jarsigner -verify` reported `jar verified`; ZIP CRC verification passed; the bundle includes `arm64-v8a`, `armeabi-v7a`, and `x86_64` native libraries. |
| **VERIFIED** | Android `key.properties` is present, all four release-signing fields are configured, and the configured keystore file exists. The alias value and all passwords were not recorded. This does **not** establish that the key is the Play Console upload key. |
| **VERIFIED** | Current source dependencies include Firebase Auth/Core/Firestore/App Check, ads/UMP, storage, network/link/share, TTS, package-info and admin image-picking/image-processing APIs. Customer review/feedback, `firebase_messaging`, and `flutter_local_notifications` dependencies were removed with those customer features. No `go_router` import/use was found. |
| **VERIFIED** | `google_mobile_ads` brings in `webview_flutter` and platform implementations transitively; the generated Android plugin registrant registers `WebViewFlutterPlugin`. No app-authored WebView screen/import was found. This is not evidence that no WebView code is packaged; Google's ad SDK may use its WebView dependency. |
| **VERIFIED** | Current static Android main-manifest permissions are `INTERNET` and `ACCESS_NETWORK_STATE`; customer notification permission/channel metadata was removed. The release manifest removes Google advertising-ID/ad-services permissions and the AdMob init provider. The debug manifest instead contains Google's sample AdMob app ID. The exact packaged release manifest was not decoded. |
| **VERIFIED** | The launcher icon currently depicts a book and the initials “DT”; this differs from the app name and needs brand-owner approval before using it as the listing icon. No feature graphic or screenshot assets were found under the Flutter `assets` directory. |
| **NOT VERIFIED** | The AAB’s embedded application ID, version, target SDK, final merged permissions, and signing-certificate identity were not independently read. `bundletool` execution was attempted but the cached library lacked its runtime dependencies. The source settings are not proof of the AAB's contents. |
| **NOT VERIFIED** | No Play Console declaration, privacy policy page, any deletion resource that may be required for admin-only accounts, current remote article set/images, production Firebase settings/rules deployment, Google Mobile Ads account/configuration, or actual end-user runtime behavior was inspected. |
| **BLOCKED** | The owner reports that an official website is not available. Settings links to `/privacy-policy/` on the source default origin `https://ven-app.onrender.com`; the URL is not confirmed as an official, public, complete, working policy resource. Do not submit it as verified. |
| **BLOCKED** | The exact release artifact needs a repeatable manifest/signing check and an install/launch smoke test before it is treated as upload-ready. The Play upload-key match has not been checked in Play Console. |
| **REQUIRES OWNER CONFIRMATION** | Final ads declaration, target age groups, official website/policy, whether Play deletion requirements apply to admin-only accounts, data-retention/sharing answers for Firebase and conditional ads, Firebase billing plan, support contact publication, developer-account creation date, and whether the configured signing key is the account's registered upload key. |

## Advertising declaration

**`UNCERTAIN_REQUIRES_OWNER_CONFIRMATION`**

Evidence:

- `google_mobile_ads` is a direct dependency. `AdConsentService`, `AdManagerService`, `BannerAdWidget`, and `NativeAdWidget` use Google Mobile Ads APIs; the app has banner/native display call sites.
- In release mode the Dart build flag `VEN_APP_ADS_ENABLED` defaults to `false`. Release ads can be gated on by build defines, consent availability, and a public Firebase setting containing production ad-unit configuration. The actual build defines and production setting were not inspected.
- Debug mode enables the ad SDK gate and the debug manifest uses a Google sample app ID. That is not evidence that production ads are shown.
- Interstitial/rewarded methods and campaign/network configuration fields exist, but no call site for the interstitial/rewarded methods or rendering of campaign/network entries was found in the reviewed app code.
- The release manifest source removes AD_ID/ad-services permissions and the AdMob init provider. The main manifest does not declare an AdMob application-ID value, while the Dart-defined `ADMOB_APP_ID` is not shown being wired into Android manifest metadata. A production ad build therefore needs a native-config/runtime check; no claim is made that the gated path currently works.
- The iOS release xcconfig's `ADMOB_APPLICATION_ID` is blank. This is not a Play blocker by itself, but it reinforces that the ad configuration and declaration must be reconciled for each release platform.

Do not answer “No ads” based only on the release flag default. Confirm the exact AAB build defines, remote settings and any paid placements/cross-promotions before choosing a Play Console answer. Google Play's “contains ads” declaration covers third-party ad SDK ads, including banner/native formats.

## App/content and data-flow overview

- The user-facing app provides article/category browsing and search, article detail, device-local bookmarks, language and text-size preferences, TTS, sharing and privacy-policy access. The customer account, feedback-submission and notification flows are removed. A protected Admin Login remains in Settings.
- Article content and image URLs are supplied dynamically by Firebase in release configuration; legacy HTTP API paths remain in code. The current live content and image rights/suitability were not inspected. No app-authored WebView screen/import was found; public pages and third-party share destinations are opened externally. The Google Mobile Ads SDK has a transitive `webview_flutter` dependency registered by the Android plugin registrant.
- Firebase Authentication is used for protected admin sign-in only. No customer registration/profile flow remains in the app. Admin UID/role checks use Firebase Auth claims and `adminRoles`.
- Bookmarks, article caches, reading history, and font/language preferences are stored locally. Reading history is capped at six items. The app does not provide in-app account deletion for customers because it no longer offers customer account creation.
- FCM is no longer a declared app dependency or runtime feature. Admin-side/back-end notification code and legacy Firestore data structures were not modified by this source-only client change.
- No direct Firebase Analytics or Crashlytics dependency/use was found. This is not a claim that Firebase or other SDKs collect no diagnostics/technical data.
- The local Firestore rules express per-user access restrictions and deletion conditions, but there is no evidence here that those rules are the rules deployed to the named Firebase project.

See [PLAY_STORE_DATA_SAFETY_WORKSHEET.md](./PLAY_STORE_DATA_SAFETY_WORKSHEET.md), [PLAY_STORE_TARGET_AUDIENCE_ASSESSMENT.md](./PLAY_STORE_TARGET_AUDIENCE_ASSESSMENT.md), and [PLAY_STORE_PRIVACY_REQUIREMENTS.md](./PLAY_STORE_PRIVACY_REQUIREMENTS.md) for supporting detail and owner decisions.

## Technical release assessment

| Item | Result |
|---|---|
| Android application ID | Source config `com.venapp.app`; AAB manifest not independently decoded. |
| iOS bundle ID | Xcode source config `com.venapp.app`. |
| Source version | `1.0.0+1`. |
| Android target/compile SDK | Source config API 36 / API 36; current Play target-level requirement appears met by source config. |
| 64-bit | Existing AAB includes `arm64-v8a` and `x86_64`; also includes `armeabi-v7a`. |
| Existing release artifact | AAB exists; archive CRC and JAR signature verification passed. Build-time/source correspondence and Play Console key match are not verified. |
| Signing setup | Local `key.properties` and configured keystore exist; all required values are populated. Credentials were not changed or disclosed. Play upload-key identity is unverified. |
| Android permissions | Current main manifest lists network state and internet only; release overlay removes advertising ID/ad-services permissions. Verify final merged manifest and runtime permission prompts from the exact candidate. |
| Release build configuration | Java/Kotlin target 17; release signing config selected; Gradle includes a release-time signing-configuration guard. |
| Static crash risks | Banner/native ad load callbacks call `setState` without checking `mounted`; a late callback after widget disposal could raise a Flutter framework exception. This was not runtime-tested. Remote content/images and SDK initialization also need smoke testing. |
| Test status | Direct-access source passed 71 Flutter tests, `flutter analyze --no-fatal-infos`, and 15/15 Firebase Auth/Firestore/Storage rules emulator tests. No release build or install smoke test was run. |

## Owner decisions required before any submission

1. Provide the official public HTTPS privacy-policy URL and confirm that it is app-specific, accessible without login worldwide, and accurately covers the final SDK/build practices.
2. Confirm with the Play Console account owner whether account-deletion declarations/resources apply to the retained admin-only accounts. The current app does not allow customer account creation; do not claim a customer deletion flow.
3. Decide the intended age groups based on the actual product/content. Do not select child age groups merely because the app can be used by children.
4. Confirm whether any release build, remote setting, ad account, cross-promotion, paid placement or monetization is enabled; then make the Play ads declaration against the exact release artifact.
5. Confirm Firebase Spark billing status, deployed Firebase rules/settings, data retention, service-provider/sharing statements, and SDK data practices. No plan upgrade or deployment was performed.
6. Confirm the support email is monitored and approved for public listing.
7. Confirm the Play Console personal developer-account creation date and whether the account's closed-testing prerequisite applies.
8. Confirm the configured release keystore is the intended Play upload key by checking the Play Console certificate; do not replace or regenerate it.
9. Validate the final AAB manifest and install/launch it on representative Android devices; supply real screenshots and approved VEN APP brand assets.

## Evidence sources reviewed

Primary project sources included `flutter_integration/pubspec.yaml`, `pubspec.lock`, `lib/main.dart`, `lib/screens/`, `lib/services/`, `lib/config/`, `lib/widgets/`, Android manifests and Gradle configuration, iOS bundle configuration, and the repository `firestore.rules`. Paths are relative to the repository root.

Policy references checked on the audit date:

- [Target API level requirements](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en)
- [Prepare your app for review (privacy policy and ads declarations)](https://support.google.com/googleplay/android-developer/answer/9859455?hl=en)
- [Data safety form](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
- [Account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en)
- [Google Play Families policies](https://support.google.com/googleplay/android-developer/answer/9893335?hl=en)
- [Prepare and roll out a release](https://support.google.com/googleplay/android-developer/answer/9859348?hl=en)
