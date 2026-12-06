# VEN APP Release Readiness Checklist

**Status:** Not ready for store submission  
**Review date:** 2026-11-01

## Verified locally

- [x] Android source application ID and namespace are `com.venapp.app`.
- [x] Android source app label is `VEN APP`.
- [x] Android source declares internet, network-state, and notification permissions.
- [x] Android Firebase config matches project `ven-app-eefd2` and package `com.venapp.app`; root and Android copies match.
- [x] Firebase Auth pilot is explicit opt-in, default OFF, and disabled in release mode.
- [x] Auth pilot fails closed for non-local emulator/API configuration; Django identity, roles, permissions, and Django auth remain authoritative.
- [x] Flutter automated suite: 42 tests passed.
- [x] Targeted Auth-pilot Flutter analysis passed. Full-project analysis reported 19 info-level diagnostics and exited 1.
- [x] Django suite: 126 tests passed; system check and migration dry-run passed.
- [x] Auth Emulator REST and isolated Django integration passed; emulator stopped.
- [x] Android Build Tools 36.0.0 installed.

## Android and build blockers

- [ ] Install and verify Android SDK Platform API 36; last SDK Manager observation still showed only API 33 installed.
- [ ] Install/use a supported JDK (JDK 17 is recommended for the configured AGP); current Java 27 is outside Gradle 9.3.1's supported range.
- [ ] Complete official Gradle 9.3.1 distribution download from `services.gradle.org`.
- [ ] Run `flutter doctor -v` with the repaired JDK/API and resolve Android-specific warnings.
- [ ] Build debug APK and verify the actual APK manifest, package ID, app label, permissions, Firebase config, and packaged contents.
- [ ] Install and exercise app on an Android emulator or physical device.
- [ ] Build a release AAB only after owner supplies production AdMob ID and secure release signing setup. Do not generate signing credentials.
- [ ] Configure production API HTTPS endpoint; existing release config rejects HTTP.

## Backend, Firebase, notification, and product verification

- [ ] Confirm owner-approved production API domain and verify all app endpoints on the deployed service. A prior project report recorded HTTP 404 responses from the configured Render host.
- [ ] Test production-like authenticated flows against an approved non-production environment without production users/data.
- [ ] Verify push notifications on real Android/iOS devices: permission prompts, token registration/refresh/removal, foreground/background/terminated delivery, taps, logout/account switching, history and preferences.
- [ ] Verify iOS APNs, provisioning, signing, Xcode and Firebase registration on macOS.
- [ ] Confirm that any planned Firebase product/service is available within the owner's selected Spark plan and its applicable quotas. Do not enable billing without separate approval.

## Store and legal owner actions

- [ ] Confirm Play Console ownership and final Android ID; confirm App Store Connect ownership/bundle identifier.
- [ ] Supply production signing and AdMob values securely; keep secrets out of source control and reports.
- [ ] Supply final privacy-policy/support URLs, company/legal details, store screenshots, graphics, and approved brand assets.
- [ ] Complete Google Play Data safety, ads, audience, content rating, app access, and any applicable news declarations.
- [ ] Complete Apple App Privacy, age rating, review notes, support/privacy details, screenshots and signing/provisioning.
- [ ] Review accessibility, startup/crash behavior, deep links, notifications, and upgrade behavior on supported devices.
- [ ] Submit to internal/TestFlight or Play testing only after the above checks; review pre-launch/device reports before production release.

## Release decision

**Do not submit to either store yet.** No Android APK/AAB or iOS IPA/archive was produced. Passing automated tests and source-level checks are not equivalent to a release build, device test, or store approval.
