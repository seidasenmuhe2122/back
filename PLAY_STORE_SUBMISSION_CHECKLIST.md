# VEN APP — Play Store Submission Checklist

**Audit date:** 2026-11-05
**Current status:** **BLOCKED — do not submit or publish from this audit.**

## 2026-12-03 local status

- [x] Android application ID source matches `com.venapp.app`.
- [x] Dart source constraint requires Dart 3.13+.
- [ ] Compatible Flutter SDK present and `flutter pub get/analyze/test` pass.
- [ ] Signed APK/AAB generated and verified.
- [ ] ADB/device smoke test completed.
- [ ] Firestore live authorization and live API credentials verified.
- [ ] Render production environment verified by the authorized owner.
- [ ] Play Console upload and submission approved by the owner.

Legend: **VERIFIED** = evidence in reviewed source/local artifact; **NOT VERIFIED** = requires artifact/console/runtime check; **BLOCKED** = prerequisite absent; **OWNER CONFIRMATION** = business or legal decision required.

## App identity and Play Console

- [x] **VERIFIED** — App name/Android label: `VEN APP`.
- [x] **VERIFIED in source** — Android application ID: `com.venapp.app`.
- [x] **VERIFIED in source** — iOS bundle ID: `com.venapp.app`.
- [x] **VERIFIED in source** — Source version `1.0.0+1` (name `1.0.0`, code `1`).
- [ ] **NOT VERIFIED** — Extract the exact AAB manifest and confirm package name, version code/name, target SDK, permissions and native SDK metadata match the intended Play app.
- [ ] **OWNER CONFIRMATION** — Play Console account holder: Ebrahim Jenberu Mekonen; personal account. Confirm the account can access the intended app/package.
- [ ] **OWNER CONFIRMATION** — Legal owner/Data Controller: Seid Asen Muhe; country: Ethiopia. Confirm the appropriate public controller/contact details for the privacy policy and listing.
- [ ] **OWNER CONFIRMATION** — Account creation date is unknown. If this personal account was created after 2023-11-13, confirm and satisfy the current closed-testing prerequisite before applying for production access.
- [ ] **OWNER CONFIRMATION** — Firebase project `ven-app-eefd2` remains on Firebase Spark; verify in Firebase Console without changing the plan.
- [ ] **OWNER CONFIRMATION** — Support email `xiosnipers12@gmail.com` is monitored and approved for the public listing.

## Privacy, data and audience declarations

- [ ] **BLOCKED** — Provide and verify the official, active public privacy-policy URL; current code default is not an approved/verified URL.
- [ ] **OWNER CONFIRMATION** — Confirm with Play Console guidance whether account-deletion declarations/resources apply to the retained admin-only accounts. Customer registration and deletion flows are absent from the current app.
- [ ] **NOT VERIFIED** — Complete the [Data Safety worksheet](./PLAY_STORE_DATA_SAFETY_WORKSHEET.md) from the exact AAB, SDK/provider docs, Firebase configuration and retention policies.
- [ ] **OWNER CONFIRMATION** — Decide intended target age groups; do not select “all ages” or child age groups without content/product review.
- [ ] **NOT VERIFIED** — Complete the Target Audience and Content declaration and IARC content rating against actual remote content and screenshots.
- [ ] **NOT VERIFIED** — Complete Play's account/data deletion questions consistently with the current no-customer-account model and any owner-confirmed admin-account requirements.
- [ ] **OWNER CONFIRMATION** — Make the ads declaration from the final release build flags, Firebase ad settings, account/placements and SDK behavior. Current audit result: `UNCERTAIN_REQUIRES_OWNER_CONFIRMATION`.
- [ ] **NOT VERIFIED** — Review reviewer access requirements; if login/admin functionality is relevant to review, provide authorized test instructions/credentials through Play Console only (never in this repository).
- [ ] **NOT VERIFIED** — Confirm any app access, financial features, content rights and other App content declarations required by Play Console.

## Account deletion and privacy UX

- [x] **VERIFIED in source** — Customer registration, sign-in, profile, feedback/review actions, and account-deletion flows are removed; Firebase Auth remains for protected Admin Login.
- [ ] **OWNER CONFIRMATION** — Confirm whether an admin-account deletion process/resource is required for Play and define how legacy Firebase account/data records are handled. No production data was changed or deleted.
- [ ] **NOT VERIFIED** — Confirm privacy policy is reachable from Settings on a fresh install and does not depend on unavailable remote policy text.
- [ ] **OWNER CONFIRMATION** — Define retention for feedback, account records, logs/backups, SDK records and deletion exceptions.
- [x] **VERIFIED locally** — 71 Flutter tests passed, `flutter analyze --no-fatal-infos` found no issues, and Firebase Auth/Firestore/Storage emulator rules tests passed 15/15. This does not verify production Firebase configuration or deployed rules.

## Ads and Families policy

- [x] **VERIFIED** — Google Mobile Ads and UMP code is in the app; banner/native rendering paths exist.
- [ ] **OWNER CONFIRMATION** — Confirm whether any ads, paid placements, campaigns, mediation, house ads or commercial cross-promotions are active in the actual release.
- [ ] **NOT VERIFIED** — Reconcile release `VEN_APP_ADS_ENABLED`/`ADMOB_APP_ID` defines and remote Firestore settings with native manifest/application-ID requirements. Source release overlay removes the AdMob init provider and ad-ID permissions; debug configuration is not production evidence.
- [ ] **NOT VERIFIED** — Resolve blank iOS release AdMob application-ID configuration if an iOS release is intended; assess independently from the Android Play declaration.
- [ ] **NOT VERIFIED** — Confirm Google Mobile Ads SDK/provider data practices and consent flow on the final Android build.
- [ ] **OWNER CONFIRMATION** — If children are in target groups, complete Families Policy, child/mixed-audience ad treatment and age-screen review before submission.

## Store listing materials

- [x] **DRAFT** — Title: `VEN APP`.
- [x] **DRAFT** — Short description (62 characters): `Browse news articles, save bookmarks, and adjust your reading.`
- [x] **DRAFT** — Full description: see below.
- [x] **DRAFT** — Category recommendation: **News & Magazines**.
- [x] **OWNER-SUPPLIED** — Support contact: `xiosnipers12@gmail.com`.
- [ ] **BLOCKED** — Approve VEN APP icon/brand assets. Current launcher image displays a book and “DT”; do not assume it is the final approved brand icon.
- [ ] **BLOCKED** — Create/approve a Play feature graphic. No feature graphic was found in the reviewed Flutter assets.
- [ ] **NOT VERIFIED** — Capture genuine screenshots from the final candidate app on representative devices; no screenshot assets were found.
- [ ] **NOT VERIFIED** — Confirm exact current Play Console dimensions/format rules for all uploaded graphics and screenshots at upload time.

### Draft full description

> VEN APP is a news-reading app for browsing articles by category and searching for topics.
>
> • Read article summaries and full articles
> • Save and revisit bookmarked articles
> • Adjust reading text size and choose English or Amharic for the app interface
> • Listen to articles with text-to-speech
> • Share article links through installed sharing apps
>
> Article content and images are supplied remotely. Bookmarks are saved on this device. Current articles require network access.

This is draft store copy, not a claim that remote content or every feature is available in every release.

### Screenshot checklist (real captures only)

1. Article feed/category browsing in the final production-mode build.
2. Search with genuine, approved content.
3. Article detail showing actual reading controls.
4. Bookmark list with real sample content.
5. Language/text-size settings.
6. Privacy-policy entry point after a verified URL is configured.
8. Use no debug banners, sample ads, fake articles, personal data or claims that do not work in the exact build.

### Graphics checklist

- Store icon: supply an approved, high-resolution 512×512 PNG (not a screenshot or a developer-only launcher asset unless approved). Current launcher icon has “DT” branding; owner approval/replacement is required.
- Feature graphic: prepare the required 1024×500 artwork after brand approval.
- Provide genuine phone screenshots; create additional device screenshots only from functioning builds and current UI.
- Check current Play Console asset specifications before upload. No images were fabricated for this audit.

## Android release engineering

- [x] **VERIFIED in source** — Target SDK 36 / compile SDK 36. Google Play's policy currently requires target API 36+ for new apps/updates from 2026-08-31.
- [x] **VERIFIED in existing AAB** — ARM64 (`arm64-v8a`) and x86_64 native libraries are present; 32-bit ARM is also present.
- [x] **VERIFIED in existing AAB** — ZIP CRC check and `jarsigner -verify` passed; bundle contains a signature file.
- [ ] **NOT VERIFIED** — Extract/inspect the AAB manifest and confirm artifact identity, SDK, permissions, metadata and ad configuration. Cached bundletool invocation could not run because runtime dependencies were unavailable.
- [ ] **NOT VERIFIED** — Compare the AAB signing certificate against the Play Console upload certificate. The local release signing configuration and keystore exist, but this comparison was not made.
- [ ] **NOT VERIFIED** — Build, install and smoke-test a fresh candidate AAB on current Android versions/devices; test anonymous article reads, local bookmarks, offline/cache behavior, deep links, admin-restricted access, ad gating and crash-free navigation.
- [ ] **NOT VERIFIED** — Exercise delayed banner/native ad loads during navigation/disposal; source callbacks update widget state without a mounted check.
- [ ] **NOT VERIFIED** — Validate final merged manifest and Google Play pre-launch report; inspect final permissions and native SDKs.
- [ ] **NOT RUN** — Unit/widget tests and release build were not run during this read-only audit. No application source or signing material was modified.

## Testing track readiness

- **Internal testing:** **Blocked pending a fresh AAB.** The previously inspected signed AAB predates the direct-access code changes. Rebuild and verify that candidate, then smoke-test privacy/contact links and app behavior. Internal-only Data Safety exemption does not itself satisfy other policy requirements.

## 2026-12-04 engineering gate

- Official Flutter 3.50.1 / Dart 3.14.0 SDK archive: PASS hash and version.
- Flutter pub get/analyze/test: BLOCKED / NOT RUN conclusively.
- Django and account-linking verification: PASS.
- Firestore emulator rules: PASS, 12/12.
- npm production audit: PASS, 0 vulnerabilities; full audit FAIL with 10 unresolved development findings.
- Android signing: BLOCKED; no active project keystore/key.properties and no credential was created or replaced.
- Fresh APK/AAB and ADB smoke tests: NOT RUN.

Final Play Store status: **BLOCKED — do not submit or publish.**
- **Closed testing:** **Blocked.** Resolve privacy/deletion links, audience/content and ads/data disclosures, validate the artifact and reviewer access. Confirm whether the personal-account creation-date testing rule applies.
- **Production:** **Blocked.** All of the above plus Play Console review, account eligibility and required testing-track prerequisites must be completed.
