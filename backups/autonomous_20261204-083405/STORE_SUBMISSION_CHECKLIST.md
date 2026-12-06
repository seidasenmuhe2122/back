# Store Submission Checklist

**Status as of 2026-11-05:** Signed AAB built; **not ready for submission**.

## Current verification status

- Django local hardening and validation are in place.
- Flutter dependency resolution is current; `flutter analyze` reported no issues
  and the full `flutter test` suite passed 111 tests on 2026-11-05. The
  additional policy URL and ad-gating tests also pass.
- Render is not accepted as a production dependency in the configured source settings.
- Firebase Auth and Firestore client integrations and local rules tests are
  present, but no live console configuration is verified. Storage and Cloud
  Functions are excluded from the Spark-only production client.
- The signed Android AAB was rebuilt and verified locally; no Firebase live
  operation or iOS release build has been verified.
- The Settings screen now links to the privacy and account-deletion pages in
  English and Amharic, using the configured HTTPS website origin. The web
  pages still need deployment and public verification.
- The signed release manifest was checked from the AAB: API 36, package
  `com.venapp.app`; release ads and AdMob auto-initialization are off, and the
  Advertising ID/Ad Services permissions are absent.
- Gradle `:app:validateSigningRelease` passed on 2026-11-05. The existing AAB's
  signature verified with `jarsigner -verify`; its self-signed upload
  certificate still must be matched against Play Console.
- No billing upgrade or production Firebase deployment has been performed by this workspace.
- Signed Android AAB built and verified locally at
  `flutter_integration/build/app/outputs/bundle/release/app-release.aab`
  (63,674,217 bytes; bundletool validation, signature, and archive integrity
  passed). SHA-256:
  `3DE26DBB740A7996B4B0F3C8F804D142A8E9C6FE79FD23B43E7759464987DF6B`.
- Play upload-certificate match, version-code availability, live Firebase
  setup/data, physical-device testing, owner/legal declarations, and store
  assets remain unverified or incomplete.

## Identity and listing material

- [x] Confirmed app name and package identity in the source: `VEN APP`, package `com.venapp.app`.
- [x] Owner-provided submission details: data controller `Seid Asen Muhe`;
  country Ethiopia; Firebase project `ven-app-eefd2`; Play Console account
  holder `Ebrahim Jenberu Mekonen`. The user reports authorization from the
  Console owner to prepare this app; Console access itself was not used.
- [x] Owner-provided support contact: `xiosnipers12@gmail.com`.
- [x] Implemented public privacy-policy and account-deletion routes in the web
  service. These are not published yet: the configured Render host currently
  returns HTTP 404 for both routes. Deploy the application and verify the live
  HTTPS pages before entering their URLs in Play Console.
- [ ] Data controller must review and approve policy wording against actual
  production operations, retention practices, and applicable law.
- [ ] Confirm Play Console ownership and release signing credentials.
- [ ] Confirm App Store Connect ownership and certificate/provisioning setup.
- [ ] Approve final store icon, splash assets, screenshots, and metadata.
- [ ] Publish and verify the final privacy policy and support contact.
- [ ] Configure and test a public HTTPS account-deletion web resource; the
  page is implemented at `/account-deletion/` but still needs deployment and
  public verification. The page provides in-app deletion and an external
  support-email request path.
- [ ] Complete age rating and content questionnaires.

## Google Play

- [ ] Validate the real Firebase project configuration and app registration in the live console.
- [ ] Match the AAB upload certificate to Play Console and verify version code
  availability and Play App Signing setup.
- [x] Generate a signed release AAB locally.
- [ ] Install/test the release AAB and complete the Play pre-launch review.
- [ ] Complete AdMob/Ads declarations and privacy/data-safety declarations if ads are used.
- [ ] Validate live Android device behavior for auth, notifications, and deep links.

## Apple App Store

- [ ] Confirm Apple Developer account ownership and provisioning.
- [ ] Complete APNs and push-notification verification on a macOS/Xcode environment.
- [ ] Build and archive the release application on a supported Apple device or hosted macOS runner.
- [ ] Verify all app-privacy and data-safety disclosures.
- [ ] Complete screenshots, metadata, and submission review materials.

## Release gate

No production submission should proceed until the live Firebase project and
published data are verified, the Spark-only feature limitations are accepted,
the signing certificate and version code are confirmed in Play Console,
physical device checks are complete, the required privacy policy/support and
web account-deletion URL are public, and all declarations/listing materials are
approved. No billing change was made or is required by this workspace.
