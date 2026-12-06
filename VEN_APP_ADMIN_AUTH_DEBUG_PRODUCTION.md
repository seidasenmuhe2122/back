# VEN APP Admin Authentication: Debug and Production

## Status summary

- The Flutter release configuration selects Firebase Authentication; it does not select `API_BASE_URL`.
- Debug builds select Firebase only when `USE_FIREBASE_EMULATORS=true`; otherwise an explicitly configured development API can be used. With neither configured, the login stays disabled and explains how to configure a debug provider.
- The Firebase Auth Emulator is only selected in debug builds. Release builds cannot enable it through Dart defines.
- Firebase project credentials in `google-services.json` and `GoogleService-Info.plist` identify the client project; they do not prove that Email/Password sign-in is enabled in the Firebase Console.
- The deployed Firestore rules and required dashboard indexes were verified on 2026-12-05, and read-only admin screens loaded on the connected device. The Authentication provider settings, account claim/role document, and Render notification configuration have not been independently verified.
- Do not treat source code, emulator tests, or the presence of client configuration as proof of a working production admin login.

## Debug: Android Emulator

Start the local Auth and Firestore emulators from a PowerShell terminal at the repository root:

```powershell
Set-Location C:\ven-app
firebase.cmd emulators:start --only auth,firestore --project ven-app-eefd2
```

In another terminal, launch the debug app:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter run `
  --dart-define=USE_FIREBASE_EMULATORS=true `
  --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2 `
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9099 `
  --dart-define=FIREBASE_FIRESTORE_EMULATOR_PORT=8080
```

The Android Emulator reaches the computer's loopback-bound emulator ports using `10.0.2.2`. The standard [firebase.json](./firebase.json) keeps the Auth, Firestore, and Emulator UI listeners on `127.0.0.1`.

## Debug: Physical Android phone

The phone and computer must be on the same trusted private network. Confirm the computer's current LAN address before starting; do not assume the checked-in development address is still valid:

```powershell
Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
  Select-Object InterfaceAlias, IPAddress, PrefixLength
```

The current checked-in phone profile uses `10.245.5.213`. If that changes, update the Auth and Firestore `host` values in [firebase.phone.json](./firebase.phone.json) and `FIREBASE_EMULATOR_HOST` in [.vscode/launch.json](./.vscode/launch.json).

Firebase CLI 15 needs JDK 21 or newer. Android builds remain configured to use the project-scoped JDK 17; the system Java 27 satisfies the emulator requirement. The Firestore-only emulator rules suite was run locally, but the Auth Emulator and phone connectivity have not been tested. If a terminal uses an older Java, point only that terminal at JDK 21+ without changing Android's JDK 17 build configuration:

```powershell
$env:JAVA_HOME = '<path-to-jdk-21>'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
Set-Location C:\VEN_APP
firebase.cmd emulators:start --only auth,firestore --project ven-app-eefd2 --config firebase.phone.json
```

Then select **VEN APP (Firebase emulators on phone)** in VS Code. Configure Windows Firewall to allow emulator access only on the **Private** profile, and only while using a trusted network. Never expose emulator ports on a public network. The regular loopback-only emulator config is unchanged.

The local profile uses Auth port `9099` and Firestore port `8080`. It does not start Functions or Storage and does not deploy rules, indexes, or data.

## Debug: local Django API (optional legacy path)

Debug builds can still use the existing Django admin API when an owner-operated development server is running:

```powershell
Set-Location C:\VEN_APP
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

From a physical phone, use a reachable private LAN address instead of loopback. Do not use this option in release builds. The source defines `POST /api/admin/login/`, `POST /api/admin/logout/`, and `GET /api/admin/dashboard/` in [news/urls.py](./news/urls.py); the handler authenticates active Django superadmins and issues expiring opaque sessions in [news/views.py](./news/views.py). This confirms local source behavior only, not a deployed HTTPS API. No production API URL has been verified.

## Production / release

The release build uses Firebase Authentication configured for the existing Firebase project. No `API_BASE_URL`, admin credential, API secret, or emulator host should be supplied:

```powershell
Set-Location C:\VEN_APP
flutter build appbundle --release
```

The Firebase Admin sign-in path requires:

1. Email/Password Authentication to be enabled in the Firebase Console.
2. The account to have a trusted Firebase `role` custom claim of `superadmin` or `editor`.
3. The matching `adminRoles/{uid}` Firestore document to have the same role.
4. Production Firestore rules to match the checked-in rules and independently enforce those claims and records for every protected read/write.

The client refreshes the Firebase ID token, verifies its role claim and matching role record before opening the dashboard, and signs out an account that fails the role check. It cannot grant claims or write role records. Firestore rules remain the server-side access control, not the Flutter screen.

## Admin operations and authorization

The app implements news, category, tag, announcement, feedback, and settings operations against Firestore. The checked-in rules allow the appropriate verified `editor` or `superadmin` role, with destructive operations restricted to Super Admin. Push delivery goes through the existing Render notification gateway using the Firebase ID token; notification history is read from Firestore. The client cannot provision roles or write to `adminRoles`.

The authorization mismatch behind the reported Firestore `permission-denied` errors is fixed in the checked-in rules: the app and existing backend treat an omitted `adminRoles/{uid}.active` field as active, while the old rules accessed that optional field directly and could deny the request. Rules now default a missing field to `true`; an explicit `false` still denies access. The Firestore Emulator suite passed 14 tests, including category, draft-news, and announcement writes for a matching editor claim and role document with no `active` field, while retaining the inactive-role denial test.

After owner authorization, only Firestore rules were deployed to `ven-app-eefd2`. A later index-only deployment added the missing `analyticsEvents(event ASC, createdAt ASC)` and `feedback(status ASC, createdAt DESC)` indexes; both report `READY`. On the connected Samsung SM-A066B, the dashboard loaded after refresh and the News, Categories, and Tags screens opened. No live content write, publication, moderation action, or notification send was performed. Independently verify the account's trusted `superadmin` or `editor` claim and matching role document, and confirm the Render notification endpoint before production write/push flows are considered verified.

## Verification commands

```powershell
Set-Location C:\VEN_APP
flutter test test\app_config_test.dart test\firebase_admin_auth_gateway_test.dart test\admin_auth_service_test.dart
flutter analyze lib\config\app_config.dart lib\services\admin_auth_service.dart lib\screens\admin_login_screen.dart lib\screens\admin_dashboard_screen.dart
```

The gateway tests use mocked Firebase identity and role data; they do not contact production Firebase. The Firestore rules suite is in `firestore-tests` and requires only the Firestore Emulator:

```powershell
firebase.cmd emulators:exec --only firestore --project ven-app-eefd2 --config firebase.json "npm --prefix firestore-tests test"
```

The latest local run completed with 14 passing tests. Owner-authorized production rules and indexes were later deployed; both required dashboard indexes report `READY`. The connected phone loaded the dashboard and read-only News, Categories, and Tags screens. No production writes, publication, moderation, or push delivery were tested.
