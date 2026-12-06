# Android Release Guide

## Continuation verification — 2026-12-03

- The independent `C:\VEN-APP\flutter_integration` tree contains a configured
  `android/key.properties` and an `app/upload-keystore.jks`. `keytool` confirmed
  alias `venapp-upload` is a valid, currently valid JKS `PrivateKeyEntry`.
- Its certificate fingerprint matches the signature on the pre-existing
  `app-release.aab`; `jarsigner -verify` and ZIP integrity validation passed.
  The AAB is a historical artifact in the independent worktree, not a build
  made during this continuation or verified against the active `C:\VEN_APP`
  source.
- The sibling historical `app-release.apk` is unsigned. It is not a release
  artifact.
- Nothing was copied, replaced, or signed during this continuation. The
  certificate still must be matched by the owner against Play Console's
  upload-certificate fingerprint before any submission.
- The active `C:\VEN_APP` project has no Android SDK/ADB installation in the
  available configured locations. No current-source APK/AAB was built.
- Exact owner action: verify fingerprint
  `73:E3:80:B5:B5:92:F2:48:70:A0:61:FE:FE:33:35:4A:97:EB:54:97:D3:B6:CC:BF:32:FB:19:E3:CF:07:36:09`
  against the Play Console upload key; provide/authorize the Android SDK 36
  setup and use of the already-existing key configuration for a build from
  the active source tree.

## Required identifiers

- Application ID: `com.venapp.app`
- App display name: `VEN APP`
- Data controller: Seid Asen Muhe (Ethiopia)
- Support contact: `xiosnipers12@gmail.com`
- Firebase project: `ven-app-eefd2`
- Play Console account holder: Ebrahim Jenberu Mekonen. The user reports
  authorization to prepare this app; Play Console credentials and access were
  not used.

## Local status (2026-11-05)

- The existing upload keystore and ignored
  `flutter_integration/android/key.properties` are configured locally.
- Gradle `:app:validateSigningRelease` passed.
- A signed release AAB was built at
  `flutter_integration/build/app/outputs/bundle/release/app-release.aab`
  (63,674,217 bytes) from the current source. Bundletool validation,
  `jarsigner` signature verification, and ZIP integrity checks passed. The
  bundle declares package `com.venapp.app`, version `1.0.0` / version code `1`,
  min SDK 24, and target SDK 36.
- The signing certificate has not been compared with the Play Console upload
  certificate; the owner must verify the match in Play Console.
- Google Play currently requires API 36 or higher for new apps and updates;
  this project targets API 36. Package ID is `com.venapp.app`; source version
  is `1.0.0+1`. Confirm the version code has not already been used in Play
  Console.
- The AAB is a signed build artifact, **not approval to submit**. Spark-only
  product limits, live Firebase configuration/data, app review, Play Console,
  legal declarations, and device testing remain unresolved.

## Required owner actions

1. Confirm Play Console ownership and Google Play App Signing setup.
2. Preserve the existing upload keystore; never regenerate or replace it.
3. Review Android icon, app permissions, network security, and store metadata.
4. Accept or defer the Spark-only limitations: no admin publishing/role
   provisioning/moderation, automated notification sender, or Firebase Storage
   uploads.
5. Complete public privacy policy, support, and Play-required web account
   deletion URL. The policy and account-deletion pages are implemented at
   `/privacy-policy/` and `/account-deletion/` on the configured Render host;
   deploy the web service and verify both public HTTPS URLs before release.
   The mobile Settings links use `PUBLIC_WEBSITE_URL`, defaulting to
   `https://ven-app.onrender.com`.
   Complete Data safety, Ads, audience, and content-rating declarations.
6. Install and exercise the release candidate on supported Android devices
   and complete Play's pre-launch testing.

## Build checklist

- Android SDK and JDK aligned to the active Flutter toolchain
- Firebase Android config verified against project `ven-app-eefd2`
- Release signing configuration validated locally
- Release ads disabled; no AdMob App ID or article website is required
- The release manifest removes the unused Advertising ID/ad-services
  permissions and the AdMob auto-initializer. Do not enable release ads unless
  a production AdMob App ID, manifest configuration, consent, and Play
  disclosures have been added and verified.
- App-owned `venapp://article/<id>` links configured
- Signed release bundle exists locally; Play upload-certificate match and
  Play Console pre-launch verification remain outstanding
- Store listing material prepared

## Do not proceed without

A valid existing release keystore, owner-approved metadata, verified live
Firebase configuration and content, acceptance of the Spark feature
limitations, required legal/store materials, device testing, and verified Play
Console provisioning.
