# VEN APP Outstanding Issues

**Status:** NOT PRODUCTION READY

**Last updated:** 2026-12-06

## 1. JDK 17 and Android toolchain

- **Status:** Fixed and verified in this continuation.
- **JDK 17 evidence:** Official Microsoft JDK 17.0.21.1 portable ZIP was
  downloaded, size `187,256,687` bytes, SHA-256
  `A07E270F86AEC056D9C2ACF981EB64A38E30814DACFADBC5F80F31C55D5A4427`,
  extracted to `C:\VEN_SDK\jdk17`, and verified by
  `C:\VEN_SDK\jdk17\bin\java.exe -version` and `javac.exe -version`.
- **Java 27 preserved:** default `java` and `javac` remain Java 27.0.1.
- **Project configuration:** [android/gradle.properties](/C:/VEN_APP/android/gradle.properties)
  uses `org.gradle.java.home=C:/VEN_SDK/jdk17`; the JDK was removed from the
  persistent user PATH to avoid affecting unrelated projects.
- **Android archive evidence:** the official command-line-tools archive is
  `148,405,829` bytes with official SHA-1
  `967EC3B35648FEC8BB5720E2745B04073767A1CE`, SHA-256
  `38B020BC7228564CED7CA5657410569F2528E1A64D4987D9A3EB5CA19C2FDF4A`,
  and 306 valid ZIP entries.
- **Installed packages:** command-line tools 24.0.0, platform-tools 37.0.3,
  platforms/android-36 2.0.0, and build-tools/36.0.0.
- **Persistent configuration:** `ANDROID_HOME` and `ANDROID_SDK_ROOT` are
  `C:\VEN_SDK\android`; [android/local.properties](/C:/VEN_APP/android/local.properties)
  points `sdk.dir` to that directory.
- **Verification:** `sdkmanager --list_installed` lists all four packages,
  `adb version` reports 1.0.41, and `flutter doctor -v` reports Android SDK
  36.0.0, JDK 17, and all Android licenses accepted.
- **Device follow-up:** an authorized Samsung SM-A066B is now connected and the
  basic install/UI smoke test passed; deeper data/authentication checks remain
  documented in section 4.

## 2. Google Play Console setup and upload-certificate association

- **Status:** local authorized signing is fixed and verified; Play Console
  setup and certificate association remain pending.
- **Keystore evidence:** the exact supplied path
  `C:\VEN-APP\flutter\_integration\android\upload-keystore.jks` was absent.
  The previously documented candidate
  `C:\VEN-APP\flutter_integration\android\app\upload-keystore.jks` and the
  existing active copy at `C:\VEN_APP\android\app\upload-keystore.jks` are
  byte-for-byte identical. Local `android\key.properties` points at the
  active copy, has all required properties, and names alias `venapp-upload`.
  Store and key passwords were exercised by successful signed builds; they
  are not recorded here.
- **Verified certificate SHA-256:**
  `73:E3:80:B5:B5:92:F2:48:70:A0:61:FE:FE:33:35:4A:97:EB:54:97:D3:B6:CC:BF:32:FB:19:E3:CF:07:36:09`.
- **Remaining owner action:** create the Play Console app for
  `com.venapp.app`, enable Play App Signing, and compare the Play upload
  certificate to the fingerprint above before uploading. The app does not yet
  exist in Play Console; no match is claimed.
- **Protection:** `.gitignore` covers `**/key.properties`, `*.jks`,
  `*.keystore`, `*.p12`, `*.pfx`, `*.pem`, and `*.key`. No key was copied,
  replaced, or regenerated in this continuation.

## 3. Signed APK/AAB and release ZIP

- **Status:** fixed and verified locally.
- **Artifacts:** signed APK and AAB are in
  `C:\VEN_APP\release-output\VEN-APP-1.0.0+1\`; the release ZIP is
  `C:\VEN_APP\release-output\VEN-APP-1.0.0+1-release.zip`.
- **ZIP evidence:** 100,357,479 bytes; SHA-256
  `466FB12FDA8824B23DE1D4134B97FFBFC5FBB22C6B5B339610B000F00B1C64E8`.
- **Verification:** APK `apksigner verify` and AAB `jarsigner -verify` passed.
  Both signatures match the authorized certificate fingerprint in section 2.
  Package ID is `com.venapp.app`, display name `VEN APP`, version `1.0.0`,
  version code `1`. APK size is 66,047,553 bytes; AAB size is 68,805,063 bytes.
- **ZIP inventory:** APK, AAB, release notes, non-secret signing/build report,
  SHA-256 sums, and owner Play Console checklist only. No signing material or
  secrets are included.

## 4. Physical-device regression test

- **Status:** basic app and read-only authenticated admin smoke tests PASS;
  production writes and push delivery remain NOT TESTED.
- **Device:** authorized Samsung SM-A066B, Android 16 (SDK 36), ADB state
  `device`. Device serial is omitted.
- **APK preflight:** checksum
  `1DC289EC6924391310F6C747B5CAC913839B252C8C012705D696E9E50C0F2E6F`
  matched; `apksigner verify` passed; package ID `com.venapp.app`.
- **Install/launch:** `adb install -r` returned `Success`; app was not installed
  before this test. Launcher resolved to `com.venapp.app/.MainActivity`, start
  returned `Status: ok`, and the app process/activity remained active.
- **UI smoke:** Home, Bookmarks, and Settings rendered and navigation between
  them worked. Home showed “No articles found for this filter”; Bookmarks
  showed “No saved articles yet.” No settings or app data were changed.
- **Sanitized logs:** no fatal crash, missing-resource, permission-denial, or
  explicit network-exception markers. Four app-tagged error messages reported
  `Invalid base format! req_base_format = 0x0` (formats `0x38` / `0x3b`);
  screens rendered and the process remained active. Follow up if a visual
  rendering defect is observed.
- **Still unverified:** article search/detail and network-backed article
  content because the news list was empty; content creation/publication,
  feedback moderation, notification history, and push delivery. No live
  production data was changed.
- **2026-12-05 reinstall follow-up:** the same signed APK was re-verified
  against SHA-256
  `1DC289EC6924391310F6C747B5CAC913839B252C8C012705D696E9E50C0F2E6F` and
  reinstalled on the authorized SM-A066B with `adb install -r` (**Success**).
  Version `1.0.0` / code `1` launched as `com.venapp.app/.MainActivity` and
  remained resumed; the sampled app log had no crash, ANR, permission-denied,
  or unhandled-exception markers. No uninstall or data clear was used.
- No APK rebuild was needed or made: the authorization and index fixes are
  server-side. The production dashboard and read-only content/category/tag
  screens have since been smoke-tested; live writes and push delivery remain
  untested.
- **2026-12-05 admin smoke:** the existing on-device session displayed the
  `superadmin` role. After the deployed indexes reached `READY`, tapping
  **Refresh dashboard** rendered metrics; the News, Categories, and Tags tabs
  opened and displayed empty states. No dashboard failure, crash, or ANR
  marker appeared in the sampled sanitized log.
- **2026-12-06 current-source build and device follow-up:** built the active
  `C:\VEN_APP` source as version `1.0.1+2`, package `com.venapp.app`. APK:
  `C:\VEN_APP\build\app\outputs\flutter-apk\app-release.apk`, 65,867,145 bytes,
  SHA-256
  `D5930883EA8F5789E9750B8989B152A94546D70A52DFD068890F8C650B91737D`.
  `apksigner verify` passed; its signer matches the existing authorized
  certificate fingerprint above.
- `adb install -r` returned **Success**. The phone reports version `1.0.1`,
  version code `2`; its original `firstInstallTime` is unchanged. The updated
  app launched and remained the resumed activity. No uninstall, data clear, or
  production write was performed.
- **On-device read-only smoke:** Home displayed a populated Firebase news
  feed; Bookmarks, Settings, and Notifications opened and rendered. The
  Bookmarks empty state appeared as expected. No fatal crash or ANR marker was
  found in the sampled log. Article-detail navigation was inconclusive: a
  detail screen was not verified, and the subsequent back navigation returned
  to TikTok; VEN APP was reopened afterward.
- **Follow-up required:** startup logged
  `Public Firebase app settings are unavailable.` during the optional version
  check. This did not prevent launch or browsing, but the public
  `appSettings/public` Firestore document must be verified/configured by the
  owner; no production settings were changed.
- **Source tests:** `flutter test` passed 140 tests; 5 emulator/integration
  tests were skipped. `flutter analyze` exited nonzero with 57 info-level
  diagnostics (mostly deprecations/style), with no error- or warning-level
  diagnostics.

## 5. npm development/test audit advisories

- **Status:** unresolved; latest full audit reports 8 findings (5 high,
  3 moderate, 0 low); production audit reports 0 vulnerabilities.
- **Affected paths:** `firebase@13.4.0` -> Firestore -> `@grpc/grpc-js@1.9.16`
  (`~1.9.0`); `mocha@12.0.3` -> `glob@13.0.7` and `minimatch@10.2.6`.
- **Advisories:** high: GHSA-m9gg-hp2v-232j and GHSA-f596-whhp-79r4 on the
  Firestore/gRPC path (also propagated through `@firebase/rules-unit-testing`);
  moderate: GHSA-qxr8-q827-836c and GHSA-c6wh-w8c3-cv3g on glob, and
  GHSA-g3hv-75wg-m249 and GHSA-c859-jr93-m5j4 on minimatch.
- **Safe remediation result:** `npm audit fix` completed without changing
  `package-lock.json`. The suggested Firebase 9.14.0 and Mocha 11.4.0 changes
  are breaking version changes; no safe in-range fix was available. No npm
  dependency or lockfile change was made, so the rules suite was not rerun for
  that dependency audit. It was later run for the admin authorization fix in
  section 6.
- **Classification:** development/test tooling only; production dependency
  audit remains clean. Do not use `npm audit fix --force`.

## 6. Admin actions and Firestore authorization

- **Status:** rules and required indexes deployed; dashboard and read-only
  admin-screen smoke tests PASS. Live content writes and push delivery remain
  untested.
- **Cause addressed:** the app and existing backend treat a missing
  `adminRoles/{uid}.active` field as active, but the previous Firestore rule
  accessed that optional field directly. The rules now use a `true` default
  when it is absent; an explicit `active: false` is still denied.
- **Additional cause addressed:** the production index list lacked the
  dashboard's `analyticsEvents(event ASC, createdAt ASC)` index and the
  feedback list's `feedback(status ASC, createdAt DESC)` index. After explicit
  owner authorization, only Firestore indexes were deployed. Both indexes
  reached **READY**. Before readiness, the dashboard displayed
  `failed-precondition`; refreshing after readiness loaded the metrics.
- **Verification:** the Firestore Emulator suite passed **14 tests**. A new
  case confirmed that a verified editor with a matching role document and no
  `active` field can create a category, save a draft article, and create an
  unpublished announcement. The existing inactive-role test still denies
  access. On the authorized SM-A066B, tapping **Refresh dashboard** after the
  indexes became ready loaded dashboard metrics; News, Categories, and Tags
  screens also opened and rendered their empty states without a visible error.
  Sanitized sampled logs showed no dashboard query failure, crash, or ANR.
- **Owner action:** independently verify the intended account's trusted claim
  and role document, and confirm the Render notification gateway configuration
  before attempting push delivery.
- **Not tested:** no article/category/announcement write, publication,
  deletion, feedback moderation, or push send was attempted on production.
  Emulator authorization tests are not proof that those live side effects
  work. The release APK was not rebuilt or replaced.

## 7. Article image latency and publication validation

- **Status:** local implementation and Firestore Emulator verification
  complete; production rules deployment and existing-record image repair
  remain owner actions.
- **Root cause:** article images use two paths. HTTPS images used
  `Image.network`, which has Flutter's in-memory image cache but no persistent
  disk cache. Firestore covers are binary blobs in
  `news/{articleId}/images/cover`; the app fetched each blob separately and
  cached only its `Future` in a 16-entry in-memory map. Null/error futures were
  retained, so transient failures could keep showing the placeholder. The
  Firestore rules and admin save/status paths also allowed published articles
  without a cover document or image URL.
- **Local changes:** article images now use a bounded, 30-day disk cache,
  smooth fade-in, and loading/error placeholders. Firestore blob reads are
  cached locally too; failed/empty reads are evicted so a later visit retries.
  New uploads resize to 1280 px and target 512 KiB (900 KiB remains the
  Firestore hard limit). Publishing now requires a valid Firestore cover blob
  and stores `firestore://news/{articleId}/images/cover`; the rules validate
  the reference and the cover document in the publish write.
- **Architecture constraint:** Firebase Storage is not configured in this
  Spark-only project; covers remain Firestore blobs rather than Firebase
  Storage download URLs. No Storage service or production data was enabled or
  changed.
- **Verification:** 19 Firestore Emulator rules tests passed, including denial
  of publication without a cover and acceptance of a batched valid cover.
  The full Flutter suite passed (142 tests; 5 skipped) after replacing the
  image-loading spinner with a branded placeholder. Targeted Flutter image,
  compression, and Firestore normalization tests passed. Release APK
  `1.0.2+3` built, its signature verified, and it installed successfully on
  the Samsung SM-A066B (Android 16). On the phone over 4G, feed photos loaded,
  two article detail screens rendered their covers, and returning to the feed
  kept the images visible. A forced cold relaunch showed the branded loading
  placeholder briefly before the images loaded; no broken/empty image boxes
  appeared in the sampled feed.
- **Owner action:** inspect existing published records and re-upload a valid
  cover for any missing/invalid image before deploying the stricter Firestore
  rules. Existing published data is not automatically backfilled.

## 8. Notification unread badge and push alerts

- **Status:** app/backend fixes and the notification route correction are
  tested locally; production deployment and push delivery remain pending.
  Deployment could not be initiated from this workspace because it is not a
  Git checkout and no Render CLI or deployment credential is configured here.
- **Root causes:** the app had no unread-announcement state connected to the
  notification bell, and opening the inbox did not persist read state. In the
  foreground, the notification display waited for an optional remote image
  download. The notification API route was declared after the general `/api/v1/`
  include, so Django resolved it to the legacy database-backed view instead of
  the intended stateless Firestore gateway. The app and server also used the
  legacy Android channel ID, whose settings cannot be updated on devices after
  channel creation.
- **Changes:** added a live Firestore announcement count with device-local read
  IDs, wired the count to the bell and marked announcements read on successful
  inbox load. Foreground alerts now display before optional image retrieval.
  The app and all server send paths use `news_updates_v2` with high Android
  priority, default sound, vibration, and badges. The explicit notification
  route now precedes the general API includes so it reaches the stateless
  Firestore gateway.
- **Verification:** Flutter tests passed (146 passed, 5 skipped); seven
  targeted backend/admin tests passed, including the route-order regression.
  Release `1.0.3+4` built at
  `C:\VEN_APP\build\app\outputs\flutter-apk\app-release.apk` (66,703,341 bytes),
  SHA-256
  `3DC9B00A3C107533DE598BC2BA9431735B5A281A726D987C91AE2D30B5241731`.
  `apksigner verify` passed and the signer matches the authorized certificate
  in section 2. The APK installed and launched on the Samsung SM-A066B; version
  code 4 remained foregrounded and sampled startup logs showed no crash. Android
  reported `news_updates_v2` at high importance with default sound, vibration,
  and badges enabled. `POST_NOTIFICATIONS` is granted and app notifications are
  allowed on the device.
- **Still unverified / owner action:** the inspected phone's previous
  `news_updates` channel was also high-importance and enabled, so its settings
  alone do not explain the missing alerts. No live push was sent. Deploy the
  updated backend from the Render-connected source repository; then perform
  the authorized test to the `all` topic. Android permission, DND, volume, and
  user channel settings can still suppress alerts. Existing production
  announcements have not been migrated or marked read.
