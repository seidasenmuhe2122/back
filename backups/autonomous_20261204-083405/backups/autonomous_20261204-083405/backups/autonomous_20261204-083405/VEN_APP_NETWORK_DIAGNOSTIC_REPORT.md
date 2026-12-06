# VEN APP Network Diagnostic Report

**Assessment date:** 2026-11-02  
**Device:** Samsung Galaxy A06 5G (`SM_A066B`)  
**Result:** Device internet works; the configured mobile API host is not
serving the expected API.

## Findings

1. Android `INTERNET` and `ACCESS_NETWORK_STATE` permissions are present in
   `flutter_integration/android/app/src/main/AndroidManifest.xml`.
2. Android Connectivity reported validated Wi-Fi and cellular networks.
   `ping google.com` from the phone resolved and received a reply. The
   workstation also resolved and reached the configured API hostname over
   HTTPS. These checks do not prove every service is healthy, but rule out a
   general device connectivity/DNS outage at test time.
3. `https://ven-app.onrender.com/` returned HTTP 200 with a VEN web frontend
   HTML page. GET requests to `/api/articles/`, `/api/categories/`,
   `/api/settings/1/`, and `/healthz/` returned HTTP 404 `Not Found`.
4. The Android UI hierarchy showed **“Unable to load articles”**, not
   **“No Internet Connection”**. The app already distinguishes HTTP/API
   failures from a missing network interface; the observed failure is an API
   route/host mismatch.
5. The configured API host is currently the debug default. Its live response
   is inconsistent with this repository's Django URL configuration, which
   declares the above API routes and `/healthz/`. The remote deployment,
   environment variables, and database were not inspected.
6. Django uses `DATABASE_URL` when present and otherwise uses local SQLite.
   The Render manifest declares `DATABASE_URL` as externally supplied. This
   repository evidence alone does not establish what is configured in the
   remote service.

## Changes made

- The Render URL is now only the debug/preview fallback. A release build gets
  no default API endpoint; an explicit release URL is required at runtime.
- Release API resolution treats `onrender.com` hosts as unconfigured.
- Android release App Links require an owner-supplied non-Render host.
- Home screen uses locally cached articles when available and shows a
  localized production-API-not-configured status instead of mislabeling the
  condition as offline.
- Cached article details remain readable when the production API is not
  configured. Feedback and FCM token synchronization report/skip the missing
  endpoint instead of crashing at startup.

## Verification

- Physical-device network validation: validated Wi-Fi/cellular; DNS and
  external ping succeeded.
- Live configured host: root HTTP 200; mobile API and health routes HTTP 404.
- `flutter build apk --debug`: passed.
- Flutter tests: 48 passed.
- `flutter analyze --no-fatal-infos`: passed; 19 existing info-level lint
  findings remain.

## Remaining action

The owner must provide the approved production API host and Android App Links
host, or authorize/complete a replacement Firebase-compatible backend. Do not
set the release API to the current Render preview. The current Firebase
project's live resources could not be verified because the Firebase CLI is not
authenticated.
