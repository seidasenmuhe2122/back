# VEN APP — Release status

## Current status — 2026-12-05

**NOT PRODUCTION READY.** Signed APK/AAB artifacts and a secret-free release
ZIP have been created and verified locally. Basic device smoke testing passed
on the Samsung SM-A066B. After the production Firestore indexes were deployed,
the authenticated admin dashboard and read-only content/category/tag screens
also loaded successfully. Live production writes, notification delivery,
initial Play Console setup/certificate association, and the remaining
development/test npm audit advisories are still open. No Play Console
certificate match is claimed.

## Continuation update — 2026-12-03

**Status remains: NOT PRODUCTION READY.**

| Area | Latest evidence | Status |
|---|---|---|
| Account-link endpoint | Source trace plus 16 focused Django regression tests passed | PASS |
| Account-link exploitable findings | None confirmed; no code change warranted | PASS |
| Flutter SDK | Official 3.50.1 archive transfer is resumable and in progress; no valid SDK executable yet | BLOCKED pending transfer/verification |
| Android signing material | A configured JKS/private-key entry is present in the independent `C:\VEN-APP` worktree and keytool validated it; owner/Play certificate match unverified | PARTIAL |
| Android SDK / ADB | No SDK manager, platform-tools, SDK root, or ADB found; the old worktree's `local.properties` paths do not exist | BLOCKED |
| npm findings | `npm audit fix --dry-run` proposes zero changes; remaining remediation crosses locked dependency ranges | FAIL — unresolved |
| Flutter pub get/analyze/test | NOT RUN — compatible SDK transfer has not finished | NOT RUN |
| Signed APK/AAB and clean release ZIP | NOT BUILT — local checks not complete | NOT RUN |

Flutter download diagnosis: the official Google Storage archive is 1,869,410,092
bytes and advertises `Accept-Ranges: bytes`. Earlier downloads failed because
large single transfers timed out and left truncated ZIP files; a shallow Git
clone also failed with an early EOF. A chunked resumable download into
`C:\SDKs\flutter-3.50.1-download-parts` is in progress, without touching
`C:\flutter` or existing project SDK paths. The archive must pass the published
MD5 check before extraction into a new SDK directory.

The valid-key report supersedes the earlier statement that no keystore existed:
the candidate remains outside the active `C:\VEN_APP` tree. It was not copied,
changed, or used to sign an artifact.

## 2026-12-03 evidence update

**Final status: NOT PRODUCTION READY**

This classification reflects verified local engineering results plus external
and toolchain blockers. It is not a claim that the application failed.

| Area | Result |
|---|---|
| Django system check | PASS |
| Django migration drift check | PASS |
| Django unit/API suite | PASS — 209 tests |
| Python dependency consistency | PASS |
| Firestore Rules Emulator matrix | PASS — 12 tests |
| Emulator production dependency audit | PASS — 0 production vulnerabilities |
| Emulator full dependency audit | FAIL — 10 development-toolchain vulnerabilities remain |
| Flutter/Dart 3.13+ validation | BLOCKED — no usable compatible SDK; existing SDK is Dart 3.3 |
| Flutter analysis/tests/pub get | BLOCKED by incompatible/missing SDK |
| Signed Android APK/AAB | BLOCKED — no release keystore/key.properties |
| ADB/physical-device smoke test | BLOCKED — no ADB/device detected |
| Live Firebase/Render verification | BLOCKED — live credentials and owner authorization required |

Verified without deployment:
- Django `manage.py check`: PASS
- Django `makemigrations --check --dry-run`: PASS
- `python -m pip check`: PASS
- Full Django suite: 209 tests passed
- Firestore emulator suite: 12 tests passed against `ven-app-eefd2`
- npm production dependency audit: 0 vulnerabilities

The existing compatible-SDK attempt was not usable:
`C:\flutter` provides Flutter 3.19/Dart 3.3.0. Existing
`C:\SDKs\flutter*` directories do not contain an executable SDK. The available
archive attempts did not contain a valid ZIP. No SDK was overwritten.

**Status: NOT PRODUCTION READY — external verification and compatible Flutter execution remain blocked.**

## 2026-12-04 continuation status

**Final status remains: NOT PRODUCTION READY.**

| Area | Actual 2026-12-04 evidence | Status |
|---|---|---|
| Git | Git 2.x installed under `C:\Program Files\Git`; the separate `C:\VEN-APP` repository was inventory-only and not rewritten | PASS |
| Flutter SDK | Official Flutter 3.50.1 archive downloaded and SHA-256 matched `33c1e3d4dd08f1136ddb9c7976cfd2b0ab20296f1565b78ba176a4cbb4e140eb`; SDK extracted to `C:\VEN_SDK\flutter\flutter` and Flutter reports 3.50.1 / Dart 3.14.0 | PASS |
| Flutter pub get/analyze/test | SDK package-tree and terminal execution remain inconsistent; `flutter pub get` was NOT conclusively executed successfully | BLOCKED |
| Account linking | 16 focused Django tests passed in 22.743s; no confirmed local vulnerability required a source change | PASS |
| Django | System check PASS; migration drift PASS; 209 tests passed in 345.823s | PASS |
| Firestore emulator | 12/12 rules tests passed twice, including after the compatible npm audit fix pass | PASS |
| npm production audit | 0 production vulnerabilities | PASS |
| npm full audit | Upgraded to Firebase 13.4.0 / rules unit testing 6.0.0 / Mocha 12.0.3; 8 findings remain (5 high, 3 moderate). | FAIL unresolved |
| Android JDK/SDK | Java 27 exists; JDK 17/Android command-line-tools official downloads remain incomplete or unverified | BLOCKED |
| Release signing | No `android/key.properties`, JKS, or keystore is present in `C:\VEN_APP`; no credentials created or replaced | BLOCKED |
| APK/AAB/device | No release build or device test completed | NOT RUN |
| Live Firebase/Render | No owner-authenticated live configuration access; no live changes performed | BLOCKED |

No application source change was made for account linking because no confirmed vulnerability was found. The final Flutter package issue must be resolved from a clean SDK extraction or stable SDK cache before Pub/Get, analysis, tests, and Android build gates can pass.
**Final local-engineering classification: RELEASE CANDIDATE is not yet established.**

The application data path is designed for Firebase Spark/Firestore. Render is limited to the authenticated notification gateway and health check. This release workspace includes the source fixes and tests documented in `VEN_APP_FINAL_VERIFICATION_2026-11-30.md`.

Do not deploy Firestore rules or perform a production migration until the Emulator Suite authorization matrix passes and the legacy-data migration has been rehearsed against a verified backup. Do not publish an APK/AAB until Flutter analysis, all tests, signed release builds, Play Console certificate matching, and physical-device regression checks pass.

Verified in this pass:
- Django system check: PASS
- Django migration drift: PASS
- Python dependency consistency: PASS
- Node/JSON syntax: PASS
- Firestore Rules Emulator suite: PASS, 12/12 tests
- Emulator test npm runtime dependency audit: PASS, 0 vulnerabilities
- Two of three focused Django failures were fixed and the focused regressions pass.
- Static rich-text asset route was fixed; production database guard tests now pass.

Found and fixed:
- `myapp/settings.py` now rejects missing or SQLite production database configuration.
- `myapp/urls.py` now serves the Rich Text Editor static asset in development/test contexts.
- `firestore-tests/package.json` now aligns `firebase` with `@firebase/rules-unit-testing` peer requirements (`firebase ^11.0.0`) from prior work.

Blocked or not run:
- Complete Django rerun after the fixes: NOT RUN because the execution environment rejected subsequent shell calls.
- Flutter/Dart tests and analysis: BLOCKED. The existing C:\flutter SDK is Dart 3.3.0; the project requires Dart >=3.13.0. A separate SDK archive was downloaded, but extraction/install execution was denied.
- Git status and repository reconciliation: BLOCKED. Git is not installed or on PATH in C:\VEN_APP, and the attempted Git installation download failed.
- Android SDK/device/release build: BLOCKED. Flutter reported no Android SDK, no signing keystore, and no confirmed connected Android device.
- Signed APK/AAB, live FCM, production Firebase access, Play Console submission, and physical-device tests: BLOCKED by credentials, owner approval, signing, or device access.

## 2026-12-04 release-pipeline continuation

**Status: NOT PRODUCTION READY.** The active Flutter SDK now executes and the
Flutter and Django regression suites pass, but Android signing/release outputs
remain blocked by missing local Android SDK components and owner-controlled
signing material.

| Area | Fresh result | Status |
|---|---|---|
| Flutter SDK root | `C:\VEN_SDK\flutter\flutter`; clean Git checkout, tag 3.50.1, Dart 3.14.0. Required executables/packages/snapshot exist. The SDK intentionally omits the legacy `version` file. | PASS |
| Flutter archive verification | The two workspace ZIP candidates failed ZIP integrity checks; neither was extracted or accepted as the active SDK. | FAIL — archive candidates invalid |
| Flutter `--version`, Dart `--version`, `doctor -v`, `pub get` | Version commands and dependency resolution exited 0. Doctor exited 0 but reports no Android SDK. | PASS / Android BLOCKED |
| Flutter analysis | `flutter analyze` reports 56 informational Flutter API deprecations and exits 1; `flutter analyze --no-fatal-infos` exits 0. Backup snapshots are excluded from analysis. | PASS with informational findings |
| Flutter tests | 139 passed; 5 skipped. | PASS |
| Django tests | Full suite: 209 tests passed after dependency security updates. | PASS |
| Python dependencies | `pip-audit --local`: no known vulnerabilities; `pip check`, Django system check and migration-drift check pass. Pins updated to Django REST Framework 3.18.2, Pillow 13.0.0, and bleach 6.4.0. | PASS |
| npm dependencies | Production audit: 0 vulnerabilities. Test packages upgraded to Firebase 13.4.0, rules-unit-testing 6.0.0, and Mocha 12.0.3; all 12 rules tests pass. Full audit: 8 development/test findings remain (5 high, 3 moderate). | BLOCKED — dev findings remain |
| Secret scan | No matches for the scanned private-key, AWS, GitHub-token, or Slack-token markers in active source/config paths; Firebase client config was excluded as public client configuration. | PASS — bounded pattern scan |
| Android SDK/JDK/ADB | Official command-line-tools download repeatedly timed out before completion; no Android SDK or ADB was installed. Only Java 27 is present; the JDK 17 per-user WinGet install had no applicable installer. | BLOCKED |
| Android release configuration | ID `com.venapp.app`; name `VEN APP`; version `1.0.0+1`; compile/target SDK 36; notification permission/channel configured; release build has a signing guard. | PASS — configuration inspection |
| Signing/APK/AAB | No active-project `android/key.properties` or keystore found. Release APK and AAB commands stopped before Gradle because no Android SDK was found. | BLOCKED |
| Device and release ZIP | `adb` is unavailable; no signed artifacts exist to package. No current release ZIP was produced. | NOT RUN / BLOCKED |
| Live Firebase/Render, deployment, Play Console | Not accessed or changed. | NOT RUN |

The precise commands, working directories, timestamps, exit codes, stdout and
stderr for the release checks are recorded alongside this report in
`verification-output/release-pipeline-run-2026-12-04.txt`. The owner must
provide or authorize use of the existing Play upload keystore locally, verify
its certificate against Play Console, and configure the ignored
`android/key.properties` without sharing credentials. Do not generate or
replace a key in this workspace.

## 2026-12-04 continuation verification

**Status: NOT PRODUCTION READY.** No application source changes or dependency
changes were made in this continuation.

- Java 27.0.1 exists. JDK 17.0.21.103 was available in WinGet metadata, but
  both machine-scope and per-user installation attempts were blocked by download
  failures/timeouts. No JDK 17 executable was found or configured.
- No Android SDK or ADB installation was found under standard SDK locations.
  The resumable official command-line-tools download reached 23,710,888 bytes
  of the 148,405,829-byte package, failed with connection reset, and was not
  accepted or extracted. Its partial SHA-256 was
  `7AFEAD235D27BDEAF500B76266FDFBDAECCACB5B2F52748926B36B1B6DCA5129`.
- The existing external candidate
  `C:\VEN-APP\flutter_integration\android\app\upload-keystore.jks` was
  verified with JDK 27 `keytool` as JKS `PrivateKeyEntry` alias
  `venapp-upload`, with certificate SHA-256
  `73:E3:80:B5:B5:92:F2:48:70:A0:61:FE:FE:33:35:4A:97:EB:54:97:D3:B6:CC:BF:32:FB:19:E3:CF:07:36:09`.
  It was not copied into `C:\VEN_APP`, modified, exposed, or used. Its
  Play Console upload-certificate match remains unverified and owner approval
  is required.
- Signed APK/AAB builds and the release ZIP remain unbuilt. The signing guard
  in `android/app/build.gradle.kts` is working and rejects an active release
  without valid local signing properties.
- The npm full audit remains unresolved in development/test tooling. The
  latest raw audit reported 10 findings (1 low, 3 moderate, 6 high) in
  `@grpc/grpc-js`, Mocha/transitive `diff`, `glob`, `minimatch`, and
  `serialize-javascript`. Production dependencies remain verified clean.
  `npm audit fix --dry-run` and force-remediation guidance did not justify a
  breaking downgrade or forced upgrade.

No live Firebase or Render access, deployment, Play Console operation, Git
operation, or release publication was performed.

## 2026-12-04 toolchain continuation

**Android SDK/JDK status: FIXED**

- The interrupted command-line-tools archive was verified corrupt/incomplete
  at `23,710,888` bytes and discarded.
- A fresh official archive was downloaded to
  `C:\VEN_SDK\android-commandlinetools.zip`; it is `148,405,829` bytes.
  Official SHA-1 `967EC3B35648FEC8BB5720E2745B04073767A1CE` matched.
- Command-line tools were extracted to `C:\VEN_SDK\android\cmdline-tools\latest`.
- Direct official Android CLI package installation completed:
  platform-tools 37.0.3, platform 36, and Build Tools 36.0.0.
- `ANDROID_HOME` and `ANDROID_SDK_ROOT` are persisted as
  `C:\VEN_SDK\android`. [android/local.properties](/C:/VEN_APP/android/local.properties)
  also has `sdk.dir=C:\\VEN_SDK\\android`.
- Microsoft JDK 17.0.21.1 portable ZIP was downloaded from the official
  Microsoft `aka.ms` distribution, SHA-256
  `A07E270F86AEC056D9C2ACF981EB64A38E30814DACFADBC5F80F31C55D5A4427`,
  and extracted to `C:\VEN_SDK\jdk17`.
- `java`/`javac` remain Java 27.0.1 by default.
  [android/gradle.properties](/C:/VEN_APP/android/gradle.properties)
  configures Gradle for JDK 17 project-locally.
- `flutter doctor -v` now reports Android toolchain healthy, Android SDK
  36.0.0, JDK 17, and all Android licenses accepted.
- `adb version` reports 1.0.41; `adb devices -l` reports no connected Android
  device.

**Remaining local blockers:** signed APK/AAB generation, release ZIP creation,
physical-device testing, and owner Play signing authorization.

## 2026-12-05 authorized signing and release verification

**Current classification: NOT PRODUCTION READY.** Local signing and release
packaging are complete; physical-device testing, Google Play Console setup,
and npm development/test advisories remain open.

### Fixed and verified

- The exact supplied candidate path
  `C:\VEN-APP\flutter\_integration\android\upload-keystore.jks` was absent.
  The previously recorded candidate
  `C:\VEN-APP\flutter_integration\android\app\upload-keystore.jks` and the
  already-present active-workspace copy are byte-for-byte identical. The
  active `android\key.properties` points to
  `android\app\upload-keystore.jks`; required properties are present, alias
  `venapp-upload` was confirmed, and both passwords were exercised by the
  successful release signing builds. No password or private key material was
  displayed or recorded.
- The authorized certificate SHA-256 is
  `73:E3:80:B5:B5:92:F2:48:70:A0:61:FE:FE:33:35:4A:97:EB:54:97:D3:B6:CC:BF:32:FB:19:E3:CF:07:36:09`.
  The source candidate and active copy have the same file SHA-256; no key was
  generated, overwritten, or copied during this continuation.
- `.gitignore` protects `**/key.properties`, `*.jks`, `*.keystore`, `*.p12`,
  `*.pfx`, `*.pem`, and `*.key`. The active workspace has no `.git` directory,
  so Git ignore/status commands could not be run.
- Flutter 3.50.1 / Dart 3.14.0 `flutter pub get` passed. Release App Bundle and
  APK builds passed using the project-scoped JDK 17 and Android SDK 36. Java
  27.0.1 remains the system default.
- Application ID `com.venapp.app`, display name `VEN APP`, version
  `1.0.0` / version code `1` were read from both the APK and AAB. Debug
  signing remains the Android default; release uses the verified upload key.
  No Firebase Storage, paid services, new backend, or unrelated Android
  configuration was introduced.
- APK `apksigner verify` passed (v2 signature); AAB `jarsigner -verify`
  passed. Both artifact certificate fingerprints match the authorized
  fingerprint above. AAB verification emitted the expected self-signed upload
  certificate warning; the cryptographic verification succeeded.

### Release artifacts created

| Artifact | Exact path | Size |
|---|---|---:|
| Signed APK | `C:\VEN_APP\release-output\VEN-APP-1.0.0+1\VEN-APP-1.0.0+1.apk` | 66,047,553 bytes |
| Signed AAB | `C:\VEN_APP\release-output\VEN-APP-1.0.0+1\VEN-APP-1.0.0+1.aab` | 68,805,063 bytes |
| Release ZIP | `C:\VEN_APP\release-output\VEN-APP-1.0.0+1-release.zip` | 100,357,479 bytes |

The ZIP contains only the APK, AAB, release notes, non-secret verification
report, SHA-256 checksums, and first-upload checklist. It contains no keystore,
`key.properties`, password, private key, service-account credential, or `.env`
file. Artifact checksums are in the ZIP's `SHA256SUMS.txt`. ZIP SHA-256:
`466FB12FDA8824B23DE1D4134B97FFBFC5FBB22C6B5B339610B000F00B1C64E8`.

### Remaining failures and blocked items

- The initial signing pass found no connected device. The owner later connected
  the authorized Samsung SM-A066B; the subsequent physical-device smoke-test
  results are recorded below.
- The Google Play Console app has not been created. The fingerprint is
  recorded for the owner, but has **not** been compared to a Play Console
  upload certificate and no upload/submission occurred.
- The latest `firestore-tests` audit reports 8 development/test findings
  (5 high, 3 moderate, 0 low). The high advisories GHSA-m9gg-hp2v-232j and
  GHSA-f596-whhp-79r4 affect
  `firebase@13.4.0 -> @firebase/firestore@4.20.0 -> @grpc/grpc-js@1.9.16`
  (`~1.9.0`); the vulnerable Firebase path also reaches
  `@firebase/rules-unit-testing@6.0.0`. Moderate advisories
  GHSA-qxr8-q827-836c and GHSA-c6wh-w8c3-cv3g affect
  `mocha@12.0.3 -> glob@13.0.7`; GHSA-g3hv-75wg-m249 and
  GHSA-c859-jr93-m5j4 affect `mocha@12.0.3 -> minimatch@10.2.6` (also
  required by glob). `npm audit fix` made no lockfile change; its suggested
  Firebase and Mocha changes require breaking version changes. Production
  audit remains clean (0). No dependency changed, so the passing Firestore
  tests were not rerun.
- Flutter/Gradle reported future compatibility warnings for the current Gradle,
  Android Gradle Plugin, Kotlin versions, and plugins applying KGP; these did
  not prevent either release build and were not changed as unrelated work.

No live Firebase/Render operation, deployment, Play Console action, or
publication was performed.

## 2026-12-05 physical-device installation and smoke test

**Overall release status: NOT PRODUCTION READY.**

### PASS

- Before installation, the exact release APK path existed. SHA-256 matched
  `1DC289EC6924391310F6C747B5CAC913839B252C8C012705D696E9E50C0F2E6F`;
  `apksigner verify` passed and reported the expected authorized signing
  certificate. Package ID is `com.venapp.app`, version `1.0.0` / code `1`,
  display name `VEN APP`.
- `adb devices -l` showed one authorized device with state `device`; device
  properties confirmed Samsung SM-A066B, Android 16 (SDK 36). Device serial
  is intentionally omitted from this report.
- `adb install -r` on the exact verified APK completed with `Success`. The
  package was not installed before this test; no uninstall or app-data deletion
  was performed.
- Launcher discovery resolved `com.venapp.app/.MainActivity`; `am start -W`
  returned `Status: ok`. Package path and version were confirmed afterward.
  The process remained present and `MainActivity` stayed resumed through the
  smoke test.
- Visually inspected Home, Bookmarks, and Settings. Home rendered the VEN APP
  title, search field, and “No articles found for this filter.” Bookmarks
  rendered “No saved articles yet.” Settings rendered normally. No settings
  controls were changed, and no content/admin actions were performed.
- A sanitized app-PID logcat sample contained no fatal crash, missing-resource,
  permission-denial, or explicit network-exception markers.

### FAIL / NON-FATAL LOG EVIDENCE

- Four app-tagged error-level messages said
  `Invalid base format! req_base_format = 0x0` for formats `0x38` and `0x3b`.
  The app remained running and all three inspected screens rendered; no
  crash was observed. This graphics/rendering log issue is recorded for
  follow-up if visual defects occur.

### BLOCKED / NOT TESTED

- Home contained no articles. The reason is undetermined; content retrieval,
  article detail/search, and network-backed data flows are not considered
  verified by the empty-state rendering.
- During this earlier basic-app smoke pass, no authentication credentials
  were entered; authenticated flows and admin operations were not tested at
  that time. The later read-only admin verification is recorded below. No
  production data was modified.
- App artifact bytes were not rebuilt, resigned, or replaced. The previously
  verified release ZIP remains unchanged.

## 2026-12-05 admin Firestore authorization fix

### PASS — local source and emulator

- Fixed an authorization mismatch in `firestore.rules`: `adminRoles/{uid}`
  documents without an `active` field are now treated consistently with the
  app and existing backend; explicit `active: false` remains denied.
- Added emulator coverage for category creation, draft-news creation, and
  unpublished announcement creation using a verified editor claim with no
  `active` field.
- The Firestore Emulator command below passed **14 tests**, including the
  existing inactive-role denial:

  ```powershell
  firebase.cmd emulators:exec --only firestore --project ven-app-eefd2 --config firebase.json "npm --prefix firestore-tests test"
  ```

### PASS — production rules/indexes and read-only device smoke

- After owner authorization, deployed **only** Firestore rules to
  `ven-app-eefd2`; later deployed **only** Firestore indexes. No data, app
  binaries, or other Firebase services were deployed.
- The production indexes now report **READY**:
  `analyticsEvents(event ASC, createdAt ASC)` and
  `feedback(status ASC, createdAt DESC)`.
- On the authorized Samsung SM-A066B, the existing signed app was launched
  without reinstalling or rebuilding. After tapping **Refresh dashboard**, the
  dashboard rendered metrics. The News, Categories, and Tags admin screens
  opened and rendered empty states. Sampled sanitized logs showed no dashboard
  query error, crash, or ANR.

### BLOCKED — production write and push verification

- No content was created, edited, published, deleted, or moderated; no push
  notification was sent. These live side effects remain unverified.
- The on-device session displayed the `superadmin` role, but the account's
  trusted token claim and role document were not independently inspected.
  Render notification gateway configuration and delivery remain unverified.
- The APK and release ZIP were not changed.

## 2026-12-05 physical-device APK reinstall follow-up

- **APK:** reverified the existing signed artifact at
  `C:\VEN_APP\release-output\VEN-APP-1.0.0+1\VEN-APP-1.0.0+1.apk`.
  SHA-256:
  `1DC289EC6924391310F6C747B5CAC913839B252C8C012705D696E9E50C0F2E6F`.
  `apksigner verify` passed; the certificate fingerprint matches the recorded
  authorized upload certificate.
- **Device/install:** authorized Samsung SM-A066B; `adb install -r` returned
  `Success`. Package `com.venapp.app`, version `1.0.0` / code `1`.
- **Launch:** `com.venapp.app/.MainActivity` returned `Status: ok`, remained the
  resumed activity, and its process remained present. The sampled app-PID
  startup log had no crash, ANR, permission-denied, or unhandled-exception
  markers.
- **Scope:** this earlier reinstall used the same APK; no rebuild was needed
  for server-side Firestore changes. Subsequent read-only admin dashboard and
  content navigation checks are recorded above. No app data was cleared and no
  live admin action was taken.
