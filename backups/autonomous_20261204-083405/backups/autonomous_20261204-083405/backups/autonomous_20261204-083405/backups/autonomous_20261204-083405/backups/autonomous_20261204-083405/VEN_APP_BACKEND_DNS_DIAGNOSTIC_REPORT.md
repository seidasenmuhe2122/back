# VEN APP Backend/DNS Diagnostic Report

**Diagnostic date:** 2026-11-02  
**Scope:** Read-only diagnostics only. No source, environment, backend, DNS, Firebase, or deployment configuration was changed.

## Summary

The original phone log recorded a genuine hostname-resolution exception, but its exact timestamp was not retained. The existing physical-device report contains the message from a brief-format logcat capture, which did not include a timestamp. A later search of the device log buffer and a fresh app launch did not reproduce that exception.

At the time of this diagnosis, both the phone and Windows could resolve/reach `ven-app.onrender.com`; Android reported validated Wi-Fi and cellular networks. Windows completed HTTPS with a verified certificate. However, the Render host returned **404 Not Found** for both the configured health-check path and the app's settings API path, even though these routes exist in the local Django source. This indicates a likely deployed-service/domain-routing or deployment/source mismatch, distinct from the earlier transient DNS error. The available evidence cannot identify the Render service binding or confirm the remote deployed revision.

## Project and APK identity

- **Actual project root:** `C:\ven-app`; `C:\myapp` is absent.
- **Flutter project:** `C:\ven-app\flutter_integration`.
- **Django project:** `C:\ven-app` (`manage.py`, `myapp`, `news`).
- **APK:** `C:\ven-app\flutter_integration\build\app\outputs\flutter-apk\app-debug.apk`.
- **Package:** `com.venapp.app`.
- **Local APK SHA-256:** `AB42F728C35B493CEEB63681B6B1089A31E41D84FF325DE733D4760A2EB63ADE`.
- **Installed APK SHA-256:** `ab42f728c35b493ceeb63681b6b1089a31e41d84ff325de733d4760a2eb63ade` (matches local artifact).

## Original device error and timestamp

The physical-device report records this exact Flutter exception:

```text
ClientException with SocketException: Failed host lookup: 'ven-app.onrender.com'
(OS Error: No address associated with hostname, errno = 7),
uri=https://ven-app.onrender.com/api/settings/1/
```

It was logged while `VersionUpdateService.fetchVersionInfo` requested `/api/settings/1/`. The report does **not** contain the logcat timestamp. The original captured log format was `brief`, without timestamps; subsequent log-buffer searches and a fresh app launch produced no matching DNS exception. Therefore, the exact original event time cannot be recovered from the available evidence and is not guessed here.

## API URL source and intended-host comparison

- `flutter_integration/lib/config/app_config.dart` reads `API_BASE_URL` with `String.fromEnvironment`. Its default is `https://ven-app.onrender.com`; the getter requires an absolute HTTP(S) URL and release builds require HTTPS.
- `VEN_APP_ANDROID_DEBUG_BUILD_REPORT.md` records the build command as `flutter build apk --debug`, with no `--dart-define=API_BASE_URL=...`.
- `flutter_integration/README.md` documents the same Render host as the default and describes an explicit `API_BASE_URL` Dart define for a separately owner-confirmed API base.
- The installed package hash matches that debug APK exactly. The exact URL evidenced by the original runtime exception is `https://ven-app.onrender.com/api/settings/1/`, consistent with the source default and recorded build command. No URL override is evidenced.
- `render.yaml` configures a Render web service named `ven-app`, sets the Render host to `ven-app.onrender.com`, and declares `/healthz` as its health-check path. This is the repository's Render preview/testing configuration. No separate owner-confirmed production API hostname was found; do not infer one or replace the configured host with Firebase or an arbitrary URL.

## Android network and TLS configuration

- `AndroidManifest.xml` declares `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE`.
- No app-specific `networkSecurityConfig` or `usesCleartextTraffic` override was found. The configured API URL is HTTPS, so cleartext HTTP is not involved.
- The current HTTPS check completed with certificate verification enabled. Python's default trust store validated hostname `ven-app.onrender.com` over TLS 1.3. The certificate presented for `onrender.com` was issued by Google Trust Services `WE1`, valid **2026-09-21 22:04:31 GMT through 2026-12-20 23:04:28 GMT**. Windows curl reported `ssl_verify_result=0`.

## DNS, reachability, and HTTP evidence

| Check | Result | Evidence |
|---|---|---|
| Windows DNS | **PASS** | `ven-app.onrender.com` resolved through Render/Cloudflare CNAMEs to `216.24.57.18` and `216.24.57.16`. |
| Phone network | **PASS at diagnostic time** | Android Connectivity reported validated Wi-Fi and validated LTE/cellular as the active default network. |
| Phone DNS/reachability | **PASS at diagnostic time** | Device `ping ven-app.onrender.com` resolved to `216.24.57.16` and received a reply. This does not prove that the earlier DNS failure was not transient. |
| TLS certificate | **PASS** | TLS 1.3 handshake, hostname validation, trust-chain validation, and certificate validity check succeeded. |
| Render root `/` | **HTTP 200** | Host is reachable and serves an HTML response. |
| Configured health path `/healthz` | **HTTP 404** | Response was `text/plain`; Render/Cloudflare response headers included `rndr-id`. |
| Django health route `/healthz/` | **HTTP 404** | Same result; local Django source defines this route. |
| App request `/api/settings/1/` | **HTTP 404** | Response was `text/plain`; this is an HTTP response, not a DNS or TLS failure. |
| Fresh app launch log search | **No matching DNS exception** | The app process started and home still displayed “No Internet Connection”; the recent log search after restart did not find the original exception. |

The GET probes suppressed response bodies. The captured response headers had `Date: Mon, 02 Nov 2026 08:03:xx GMT`, `Server: cloudflare`, and `rndr-id` values. No credentials or tokens were sent or displayed.

## Local Django route evidence

- `myapp/urls.py` defines `healthz/` and includes `news.urls` under `api/`.
- `news/urls.py` registers the `settings` router, which corresponds to `/api/settings/1/`.
- `render.yaml` declares `/healthz` as its service health-check path.

Thus, both probed application paths are represented in the local project. Their live 404 responses do not establish whether the current Render deployment runs this project/revision or whether the host is attached to the expected service.

## Diagnosis by failure category

- **Device internet connectivity failure:** Not supported at diagnostic time; Android showed validated Wi-Fi/cellular, and the phone reached the resolved host by IP.
- **DNS resolution failure:** Confirmed in the earlier Flutter exception, but not reproducible during this diagnosis. A transient/device-resolver-specific failure remains possible. Android reported Private DNS mode `opportunistic` with specifier `dns.adguard.com`; this is an observation, not proof that Private DNS caused the earlier error.
- **Incorrect API base URL:** No mismatch with the repository's current debug default or Render preview configuration was found. The installed APK matches the artifact built with no recorded API-base override. Whether this Render preview host is the currently owner-intended API host cannot be independently established from repository files.
- **Backend host unavailable:** Not currently; DNS, TCP/TLS, and HTTP responses succeeded.
- **TLS/certificate failure:** Not supported; certificate and hostname verification succeeded.
- **Backend application/deployment error:** The live health and settings paths both return 404, while local Django source defines them. A wrong/stale Render service binding, stale deployment, or remote/local source mismatch is the leading explanation for the current unusable API. Confirm with the deployment owner; this diagnostic cannot inspect Render's service dashboard or deployed revision.

## Recommended minimal next step — approval required before changes

Ask the Render/deployment owner to verify that `ven-app.onrender.com` is attached to the intended Django web service and that its deployed revision includes the local `healthz/` route and `news` API routes. Have the owner confirm the expected health URL returns HTTP 200 and that `/api/settings/1/` returns the expected API response. If Render is only a preview and a different backend base is intended for this debug test, obtain that exact owner-approved HTTPS URL before any APK build change. Separately, if the original phone DNS error recurs despite validated connectivity, troubleshoot the phone's resolver with the owner/user; do not change Private DNS settings without approval.

No fix was implemented or attempted. No production data, API credentials, Firebase settings, Render configuration, DNS records, billing, signing keys, or deployment state were changed.
