# VEN APP — Google Play release preparation report

> **Source-state update:** The implementation below describes the earlier
> Spark-only customer-auth/FCM baseline and is historical where it conflicts
> with the current direct-access client. Customer registration/profile,
> feedback submission, and customer notification flows have since been
> removed; Firebase Auth remains only for protected Admin Login, and bookmarks
> are device-local. The prior signed AAB is stale for this source state. The
> current evidence is in [PLAY_STORE_PREPARATION_AUDIT.md](./PLAY_STORE_PREPARATION_AUDIT.md)
> and [PLAY_STORE_SUBMISSION_CHECKLIST.md](./PLAY_STORE_SUBMISSION_CHECKLIST.md).

## Outcome

The project is **not ready for Google Play submission**. The requested Firebase
Spark-only architecture now preserves core Auth/Firestore workflows and uses
strict owner-scoped rules for supported client operations. It does not provide
parity for trusted admin writes, account cleanup guarantees, image uploads,
moderation, analytics, or automated notification sending. Those features are
clearly deferred rather than routed through an untrusted client or another
provider. No Firebase production resources were changed.

**Audit update (2026-11-05):** The existing upload keystore and local signing
properties are present and `:app:validateSigningRelease` passes. Release ads
are disabled without a Manifest App ID. The unnecessary external article-host
requirement has been removed; sharing/deep links use `venapp://article/<id>`
when no HTTPS article site is configured. No signed release AAB was built,
consistent with the owner's explicit instruction. The findings and commands
below that refer to missing signing files or the former host guard are
historical and superseded.

The latest checks are: Flutter tests **109 passed**; Functions unit tests
**4/4 passed**; Firestore/Storage rules tests **15/15 passed**; Functions
emulator tests **6/6 passed**; formatting passed. `flutter analyze
--no-fatal-infos` exits 0 with **4 informational** Firebase Messaging
deprecation notices and no warnings/errors. The prior release-signing and
manifest checks passed. No AAB was built and no Firebase resources were
deployed or billed.

## Work completed

- Added a fail-closed AdMob build configuration. In release, ads remain disabled
- Kept the existing no-ads release behavior; removed the Android release
  AdMob Manifest placeholder and App ID requirement. The ad SDK and debug
  test configuration remain available for a future release.
- Removed the Gradle release requirement for an external article-link host.
  App-owned `venapp://article/<id>` links now support article opening and
  sharing without an external website.
- Fixed stale editor authorization after demotion: privileged Functions now
  verify the authoritative role record, and Firestore/Storage rules compare
  that record to the token. Account deletion also checks current role state.
  No roles or user data were changed.
- Removed Cloud Functions and Cloud Storage from Flutter's dependencies and
  app runtime. Auth/profile/bookmark and notification-preference operations
  remain on Firebase Auth/Firestore; existing `imageUrl` values still display.
- Added owner-only Firestore cleanup for account deletion, with a deletion
  lock, bounded batches, role protection, retryable partial-cleanup messaging,
  and explicit non-atomic behavior before Firebase Auth self-deletion.
- Kept feedback available to signed-in users with a bounded owner-scoped
  Firestore record. Admin feedback review and all content mutations remain
  disabled because trusted server-side functionality is not available on Spark.
- Kept FCM receiving through public announcement/article topics and local
  preference synchronization. No device token or server credential is sent to
  an app-side notification sender; automated/per-user sends and notification
  history creation remain deferred.
- Made Firebase-backed admin content viewing explicitly read-only; image
  upload/processing and writes are disabled rather than moved into client code.
- Prepared Play listing, Data safety, and owner action materials in
  [`play_store_release/`](./play_store_release/).
- Preserved all existing work. No Firebase production changes, billing changes,
  data migration, notification send, commit, or push were performed.

## Readiness

| Area | Status |
|---|---|
| Firebase Spark core | Auth, Firestore reads, owner-scoped profiles/bookmarks/preferences, and FCM receiving are implemented; production quotas/App Check enforcement remain unverified. |
| Spark feature parity | **Blocked** — trusted admin content changes, moderation, analytics, image uploads/processing, automated notification delivery, and complete atomic account deletion are unavailable. |
| Android identity/config | IDs and local signing configuration verified; release signing validation passes. |
| Android ads | Safely disabled by default for release; no real AdMob ID supplied. |
| Android app-owned links | `venapp://article/<id>` configured; verified HTTPS App Links remain optional. |
| Android AAB | Not built by owner instruction; Spark backend blocker remains. |
| iOS | Not release-ready — signing, APNs, App Store Connect, and macOS/Xcode validation remain. |
| Privacy/store declarations | Drafts only; policy URL, support contact, account-deletion web URL, legal facts, art, and screenshots missing. |

## Local validation

| Command/check | Result |
|---|---|
| `dart format` on updated Dart files | Exit 0; formatting verified. |
| `flutter analyze --no-fatal-infos` | Exit 0; 0 warnings/errors and 4 informational Firebase Messaging deprecations. Plain `flutter analyze` exits 1 because infos are fatal in this configuration. |
| `flutter test` | Exit 0; **109 passed, 0 failed, 0 skipped** in the latest run. |
| Full `flutter analyze` | Exit 1; **0 errors, 0 warnings, 6 informational FCM deprecations** in `notification_service.dart` at lines 112, 162, 171, 190, 202, and 466. |
| `npm.cmd test` in `firebase/functions` | Exit 0; TypeScript build and **4/4 unit tests passed**. |
| `firebase emulators:exec` rules/function tests (demo project) | Exit 0; **15/15 Firestore/Storage rules tests and 6/6 Functions emulator tests passed**. Functions source tests were run locally only and are not called by the Spark-configured app. Emulator emitted Java 27 `sun.misc.Unsafe`/runtime deprecation notices. |
| `manage.py test` | Exit 0; **163 Django tests passed**. |
| `:app:validateSigningRelease` and `:app:processReleaseManifest` | Exit 0; existing local signing and Android release manifest configuration validated. |
| Android release AAB | **Not built** by explicit owner instruction; Spark backend blocker remains. |

The workspace already contained extensive user changes; they were not reset,
stashed, cleaned, committed, or pushed. Emulator tests used the demo project;
no Firebase resources or production data were changed.

## Files changed for this task

- `flutter_integration/android/app/build.gradle.kts` and Android manifests —
  remove release-only AdMob and article-host requirements; preserve signing
  and debug test ads, and add the app-owned article link.
- `flutter_integration/ios/Flutter/Release.xcconfig` and
  `flutter_integration/ios/Runner/Info.plist` — disable release ads and
  register the app-owned URI scheme.
- `flutter_integration/lib/services/deep_link_service.dart`,
  `share_service.dart`, and `article_detail_screen.dart` — make article links
  and sharing independent of an external domain.
- Firebase Functions source, Firestore/Storage rules, and emulator tests —
  enforce current role state so revoked editor tokens cannot retain privileges.
- Focused Flutter link tests, [README.md](./flutter_integration/README.md),
  [Android release guide](./ANDROID_RELEASE_GUIDE.md), deployment and
  operations checklists, and Play release documentation — keep instructions
  consistent with the new configuration and remaining blockers.

## Exact next steps

1. Owner resolves the Spark-only architecture incompatibility without changing
   billing unless separately authorized.
2. Keep the existing upload keystore and local properties safe; do not
   regenerate or expose credentials.
3. Decide on an approved Spark-compatible architecture for Functions/Storage
   dependent features. Do not enable billing or use Django/Render as fallback.
4. Provide a privacy policy, account-deletion URL, support contact, and
   accurate store/legal declarations; approve screenshots and feature graphic.
5. After backend limitations are resolved, separately authorize a signed AAB
   build and complete physical-device and Play Console review.

---

## Revalidation — 2026-11-05

> This section is newer than the earlier snapshot above and supersedes its
> local validation counts and asset inventory. The report existed before this
> revalidation; the earlier work and user-created files were preserved.

### Release status

**BLOCKED.** The app cannot be submitted under the required Firebase Spark-only
constraint with its current production architecture. No signed release AAB was
built or verified.

### Repository and identity

- Repository branch: `main`. At the start of this work the worktree already
  contained 56 modified paths, 209 untracked paths, and 18 ignored paths. At
  the end it contains 63 modified paths, 209 untracked paths, and 18 ignored
  paths. The original user changes were not reset, cleaned, checked out,
  committed, or pushed.
- Android application ID / namespace: `com.venapp.app`; iOS bundle ID:
  `com.venapp.app`; display name: `VEN APP`.
- Android Firebase config matches project `ven-app-eefd2`, project number
  `993857352345`, and package `com.venapp.app`. The iOS Firebase plist matches
  the project ID, project number, and bundle ID. Values were checked without
  printing Firebase keys.
- Flutter package version: `1.0.0+1` (Android version name `1.0.0`, code `1`).

### Toolchain and configuration

| Component | Verified value |
|---|---|
| Flutter / Dart | 3.47.9 / 3.13.7 |
| Active Java for Android | Microsoft JDK 17.0.21 |
| Java used for Firebase emulators | Installed JDK 27.0.1; emulator tooling emitted a `sun.misc.Unsafe` deprecation warning |
| Android compile / target / minimum SDK | 36 / 36 / 24 |
| Android Java / Kotlin bytecode target | 17 / 17 |
| Gradle wrapper / Android Gradle Plugin / Kotlin plugin | 9.3.1 / 9.1.0 / 2.4.0 |
| Google Services Gradle plugin | 4.4.4 |

The debug APK build succeeded. Its embedded metadata reports package
`com.venapp.app`, version code `1`, version name `1.0.0`, and SDK 36. This is
not a release-signed artifact. Flutter also warned that several current plugins
still apply Kotlin Gradle Plugin rather than the newer built-in Kotlin
integration; the debug build succeeds, but plugin compatibility must be
rechecked before a future Flutter upgrade.

### Validation results

| Check | Result |
|---|---|
| `flutter pub get --offline` | Passed; dependencies resolved. Seven packages have newer versions outside current constraints; none were arbitrarily upgraded. |
| `dart format lib test` | Passed; mechanically formatted 24 Dart files. Follow-up format check reported 60 files, 0 changed. |
| `flutter analyze` | Exit 1: no errors or warnings; 6 informational Firebase Messaging deprecation notices in `notification_service.dart`. They were not suppressed. |
| Full `flutter test` | Passed: 106 tests, 0 failed. |
| `npm.cmd test` in `firebase/functions` | Passed: TypeScript build and 4/4 unit tests. |
| Functions/Auth/Firestore/Storage emulator suites | Passed locally with demo project ID: Functions 6/6 and Firestore/Storage rules 14/14, including stale-role revocation. No production service was targeted. |
| Django backend suite | Exit 0; **163 passed**. |
| `:app:validateSigningRelease` and `:app:processReleaseManifest` | Exit 0; existing local signing configuration and release manifest processing passed. Secret values were not displayed. |
| `flutter build apk --debug` | Passed; `build/app/outputs/flutter-apk/app-debug.apk` exists (202,146,094 bytes). APK metadata verified with `aapt`. |
| Android release AAB | Not built, as explicitly prohibited. There is no current claim of signed-AAB readiness. |

The emulator run wrote its local Firestore emulator log to the pre-existing
root `firestore-debug.log`; the file was not deleted. No production rules,
indexes, functions, data, or billing settings were changed.

### Security and privacy review

- No obvious embedded API-key, private-key, or credential-assignment patterns
  were found in the reviewed Flutter `lib`, Android app sources, or Functions
  source. This static scan is not a substitute for reviewing owner-managed
  service settings or every dependency.
- Production builds enable Firebase rather than silently falling back to
  Django/Render. The legacy `API_BASE_URL` code path is not selected when the
  release Firebase backend is enabled.
- Firestore rules deny client writes to news, content metadata, and role
  records; user-owned data paths and feedback cleanup are scoped to the
  authenticated UID. Feedback creation is bounded and owner-verified.
  Privileged Functions source still requires server-verified custom claims and
  the authoritative `adminRoles` record; the Flutter app no longer calls it.
  Stale editor-token checks remain in the rules and Functions source.
- Release runtime code activates Firebase App Check with Play Integrity on
  Android. Live App Check enforcement, production Auth settings, deployed
  rules/indexes, and service-account IAM were not verified in the Firebase
  Console.
- The source manifest declares Internet, network-state, and notification
  permissions. The merged debug APK also contains plugin-added wake-lock,
  vibration, FCM/GMS, foreground-service, advertising-ID, and Android
  AdServices permissions. These were not removed because their dependency
  manifests support the included notification/optional-ad SDKs. Ads remain
  disabled by default in release, but the owner must review SDK/data disclosures
  against the final binary.
- The app uses user account/profile data, feedback, bookmarks, notification
  preferences/history, and FCM topic subscriptions. Firebase-backed app code
  no longer uploads device tokens or includes an FCM server credential. The existing
  [`play_store_release/DATA_SAFETY_PREPARATION.md`](./play_store_release/DATA_SAFETY_PREPARATION.md)
  remains a preparation checklist, not a completed legal declaration or
  privacy policy.

### Firebase Spark compatibility

Firebase's current documentation states that Cloud Functions requires the
Blaze plan and Firebase Storage buckets are not accessible on Spark. See
[Cloud Functions quotas and billing](https://firebase.google.com/docs/functions/quotas)
and the [Cloud Storage plan FAQ](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024).
The Flutter app no longer depends on or invokes Cloud Functions or Cloud
Storage. Their source and strict Storage rules remain in the repository for
future separately approved use; nothing was deployed.

| Existing feature | Spark status / implementation | Limitation |
|---|---|---|
| Firebase Authentication and profiles | Works using Firebase Auth and owner-scoped Firestore `users/{uid}` documents. Roles remain server-issued; clients cannot write `adminRoles`. | Live Auth configuration and quotas were not verified in the Firebase Console. |
| Bookmarks and profile data | Works in Firestore with owner UID checks and field validation. Existing reads remain intact. | Subject to Firestore quotas and connectivity. |
| Account deletion | Reauthenticates, writes a one-way deletion marker, deletes known owner-owned subcollections/documents in bounded batches, then calls Firebase Auth self-deletion. Rules block further owner writes after cleanup starts and prevent users deleting role-bearing accounts. | **Not atomic.** Partial Firestore cleanup is reported and retryable; if Auth deletion fails after cleanup, Firestore data is already removed but the Auth account remains. Unknown data paths cannot be cleaned automatically. No data was deleted during this work. |
| Feedback submission | Signed-in email users can create one bounded active feedback document under their UID; rules prevent spoofing and reads are limited to the owner or current content admins. | No guest feedback or server-side rate limiting. Admin review is disabled. |
| FCM notifications | The app can receive messages; signed-in users' preferences control subscription to public article/announcement topics. FCM server credentials are not present in the app. | Sending is not available from the app. An owner may manually send a public topic message from Firebase Console; topic delivery is not per-user, and no server-generated history is created. |
| Article images | Existing valid `imageUrl` values continue to display. | Storage-path resolution, uploads, optimization, and cleanup are disabled. Images available only by Storage path may not render. |
| Admin dashboard/content | Admin sign-in checks refreshed claims and the current `adminRoles` document; content reads remain rules-protected and UI is explicitly read-only. | Analytics, content/category/tag writes, moderation, and role administration need trusted server-side functionality. |
| Firestore news | Published article reads/search continue from Firestore; Firestore rules keep writes denied. | Publishing/editing/deletion cannot be done from the app on Spark. |

No client-side role grants or privileged content writes were introduced, and no
replacement infrastructure was added. Do not enable billing, deploy functions,
or route production to Django/Render as a workaround.

### Signing, ads, AAB, and Play materials

- The existing upload keystore and ignored `android/key.properties` are
  present locally. Both are excluded from Git, and neither is tracked. Gradle
  signing validation passed; secrets were not displayed.
- Release ads are disabled, the Android release Manifest has no AdMob App ID,
  and the iOS release config has no production AdMob ID. The AdMob SDK
  implementation and debug test configuration remain available.
- The obsolete `ARTICLE_LINK_HOST` build guard was removed. Native
  `venapp://article/<id>` links and sharing work without an external website.
  Verified HTTPS links remain optional.
- **No signed AAB was built** because the owner explicitly prohibited it. A
  successful signing validation is not a signed-bundle verification.
- The dedicated 512 × 512 icon candidate
  [`google_play_icon_512.png`](./flutter_integration/store_assets/google_play_icon_512.png)
  exists; owner approval is unverified. No feature graphic or release
  screenshots were found.
- Store listing and release-note drafts, Data safety preparation, asset
  checklist, and declaration preparation are in
  [`play_store_release/`](./play_store_release/). The privacy-policy and
  account-deletion URLs, support contact, Play Console access, owner-confirmed
  target audience/content rating, reviewer account if needed, feature graphic,
  and release screenshots remain manual requirements.

### Files changed during this revalidation

- Mechanically formatted 24 existing Dart files; no intended behavior changes:
  `app_localizations.dart`, `app_localizations_am.dart`,
  `app_localizations_en.dart`, `bookmarks_screen.dart`,
  `feedback_screen.dart`, `notification_history_screen.dart`,
  `settings_screen.dart`,
  `ad_manager_service.dart`, `admin_feedback_service.dart`,
  `bookmark_service.dart`, `firebase_content_repository.dart`,
  `firebase_runtime.dart`, `font_size_service.dart`, `language_service.dart`,
  `reading_history_service.dart`, `share_service.dart`, `tts_service.dart`,
  `banner_ad_widget.dart`, `native_ad_widget.dart`, and five existing test
  files (`article_detail_screen_test.dart`, `auth_screen_test.dart`,
  `auth_service_test.dart`, `firebase_content_repository_test.dart`, and
  `local_data_services_test.dart`).
- Updated `play_store_release/STORE_LISTING_DRAFT.md` and
  `play_store_release/RELEASE_CHECKLIST.md` to reflect the verified icon
  candidate and missing visual assets; added secure, owner-controlled signing
  and recovery instructions to the checklist.
- Added `play_store_release/PLAY_CONSOLE_DECLARATIONS.md` and marked
  `RELEASE_CONFIGURATION.md` as superseded where its prior API/backend
  instructions conflict with the current Firebase-first release.
- Added this current audit without replacing the earlier report content.
- No dependency versions were intentionally changed. `pubspec.lock` and
  generated dependency state were already dirty at the start; those files were
  not reverted. No production configuration or Firebase resources were
  changed.

### Spark-only implementation files changed in the latest pass

- `firestore.rules` and `firebase/rules_tests/rules.test.cjs` — bounded
  authenticated feedback creation; owner-only cleanup of owned feedback,
  notification history, preferences, profiles, bookmarks, devices, and profile
  documents; deletion-lock rules; tests for cross-user denial and retries.
- `flutter_integration/lib/services/firebase_auth_service.dart` and
  `flutter_integration/lib/screens/account_screen.dart` — reauthenticated
  owner cleanup before Firebase Auth self-deletion and non-atomic/incomplete
  cleanup messaging; administrator accounts remain protected.
- `flutter_integration/lib/services/feedback_service.dart` and
  `flutter_integration/lib/screens/feedback_screen.dart` — Spark Firestore
  feedback path for signed-in email users.
- `flutter_integration/lib/services/notification_service.dart` — no callable
  token registration; user preferences synchronize public FCM topic
  subscriptions while receiving/tap handling remain.
- `flutter_integration/lib/services/admin_auth_service.dart`,
  `admin_feedback_service.dart`, `admin_content_service.dart`,
  `flutter_integration/lib/screens/admin_dashboard_screen.dart`, and
  `firebase_content_admin_screen.dart` — current-role checks, read-only admin
  content, and visible disabled states for unavailable analytics, writes, and
  moderation.
- `flutter_integration/lib/services/firebase_content_repository.dart` —
  removed Storage URL/upload usage while preserving Firestore content and
  existing direct image URLs.
- `flutter_integration/lib/services/firebase_runtime.dart`,
  `flutter_integration/lib/config/app_config.dart`,
  `flutter_integration/pubspec.yaml`, and the resolved `pubspec.lock` — remove
  Functions/Storage SDK dependencies and emulator wiring from the Flutter app.
- No production Firebase data or configuration was changed.

### Remaining manual actions and exact local commands

1. Decide whether the listed Spark-deferred features are acceptable for an
   initial release. If full admin/moderation/image/automated-notification
   parity is essential, it cannot be provided under the current no-Blaze/no-
   external-provider constraint; do not silently switch to Django/Render.
2. Preserve and securely back up the existing upload keystore; never generate
   or replace it. Its ignored local signing configuration has already passed
   Gradle validation. Never display or transmit passwords.
3. If sending a public announcement is needed, an authorized project owner may
   use Firebase Console to send to `ven_app_articles` or
   `ven_app_announcements`; delivery is not per-user and is not sent by the app.
4. No article website or `ARTICLE_LINK_HOST` is required. Verified HTTPS App
   Links can be added later if an owner-controlled domain is selected.
5. If ads are intentionally enabled in a later app version, configure a real
   native AdMob App ID and ad-unit IDs; Admin-managed settings alone cannot
   replace the installed Android Manifest App ID.
6. Publish the privacy policy and account-deletion URL, provide support
   contacts, complete owner/legal Play declarations, approve listing assets,
   and perform physical-device/release-candidate review before submission.
