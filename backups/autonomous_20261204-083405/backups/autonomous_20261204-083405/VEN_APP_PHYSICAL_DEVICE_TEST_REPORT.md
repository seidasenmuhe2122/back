# VEN APP Physical Device Test Report

**Date:** 2026-11-02  
**Result:** Debug APK installed and launched. The home screen rendered, but backend DNS failure blocked content and deeper navigation checks were inconclusive.

## Device

- **Manufacturer/model:** Samsung SM-A066B (Galaxy A06 5G)
- **Android version:** 16 (API 36)
- **ADB status:** `R7AY20E5NLP device` (`product:a06xxx`, `model:SM_A066B`)
- **USB diagnostics:** Windows identifies the Samsung phone over USB/MTP. ADB reports it authorized.

## APK verification

- **Requested APK path:** `C:\myapp\flutter_integration\build\app\outputs\flutter-apk\app-debug.apk` — not present; `C:\myapp` does not exist in this environment.
- **APK inspected:** `C:\ven-app\flutter_integration\build\app\outputs\flutter-apk\app-debug.apk`
- **Package/application ID:** `com.venapp.app`
- **Application label:** `VEN APP`
- **Size:** 198,036,288 bytes (approximately 188.8 MiB)
- **SHA-256:** `AB42F728C35B493CEEB63681B6B1089A31E41D84FF325DE733D4760A2EB63ADE`
- **Build type:** Debug; the APK manifest contains `android:debuggable=true` and the inspected artifact is `app-debug.apk`.

## Installation and smoke tests

| Test | Result | Notes |
|---|---|---|
| Detect device through ADB | **PASS** | ADB reported serial `R7AY20E5NLP` with status `device`. |
| Verify APK identity and debug build | **PASS** | Package `com.venapp.app`, label `VEN APP`, manifest `android:debuggable=true`. |
| Check installed package/version | **PASS** | Package version is `1.0.0` (versionCode `1`). It was not listed as an installed third-party app before installation. |
| Install/update while preserving app data | **PASS** | `adb install -r` returned `Success`. No uninstall or data clearing was performed. |
| Launch and startup screen | **PASS** | The app launched and rendered its home screen. ADB confirmed `com.venapp.app/.MainActivity` as top resumed activity; process PID `14403` remained active. |
| Login and registration screens | **NOT TESTED** | No account was used. UI navigation could not be reliably exercised via the ADB touch attempts. |
| Navigation between main screens | **NOT TESTED** | Home showed Saved, Notifications, Account, and Settings controls. ADB taps at the reported button bounds did not yield a verifiable screen change; no success is claimed. |
| Profile screens | **NOT TESTED** | No profile screen was verified. |
| Existing user-facing features | **NOT TESTED** | Home/search/filter UI rendered, but no articles were available and backend connectivity failed. |
| Notification permission prompt and notification screen | **NOT TESTED** | No prompt/screen was verified and no notification was sent. |
| Back navigation and app resume | **PASS** | Back on the home screen left the app visible. Sending Home backgrounded it; relaunching the activity brought VEN APP back to the foreground with its process still active. |
| Physical-screen layout | **PASS (home screen only)** | Home screen was captured/rendered on the 720x1600, density-300 display. It showed the VEN APP header, no-internet banner, search/filter, and empty-results message. Other screens were not validated. |
| App crash/fatal exception logcat review | **FAIL** | The process remained active and no Android `FATAL EXCEPTION` was observed in the inspected logs. Flutter did log an unhandled asynchronous `ClientException`/`SocketException`: DNS lookup for `ven-app.onrender.com` failed during the read of `/api/settings/1/` (`VersionUpdateService.fetchVersionInfo`, `main.dart`). The home screen displayed “No Internet Connection”. Graphics logs also included `E/com.venapp.app: Invalid base format` (formats `0x38`/`0x3b`); the home screen still rendered. |

## Blocker and safest next action

The app's backend hostname could not be resolved on the phone, so its home feed was empty and further user-facing checks were limited. Verify the phone's network/DNS connectivity, then retry the UI checks. Do not change production settings or use a real account. The installed app may remain on the device; no uninstall or data clearing was performed.

## Safety confirmation

The debug APK was installed using `adb install -r`; no app was uninstalled or cleared. No production data, billing, signing keys/configuration, backend settings, Firebase Auth settings, AdMob configuration, or deployment settings were changed. No real account, application submission, or notification was used.
