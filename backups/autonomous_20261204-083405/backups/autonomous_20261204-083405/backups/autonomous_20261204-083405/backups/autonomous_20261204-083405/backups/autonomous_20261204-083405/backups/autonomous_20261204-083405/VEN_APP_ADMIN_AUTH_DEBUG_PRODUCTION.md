# VEN APP Admin Authentication: Debug and Production

## Status summary

- The Flutter release configuration selects Firebase Authentication; it does not select `API_BASE_URL`.
- Debug builds select Firebase only when `USE_FIREBASE_EMULATORS=true`; otherwise an explicitly configured development API can be used. With neither configured, the login stays disabled and explains how to configure a debug provider.
- The Firebase Auth Emulator is only selected in debug builds. Release builds cannot enable it through Dart defines.
- Firebase project credentials in `google-services.json` and `GoogleService-Info.plist` identify the client project; they do not prove that Email/Password sign-in is enabled in the Firebase Console.
- The live project's Authentication provider settings, existing admin users/claims, deployed Firestore/Storage rules, and production login have not been verified from this checkout.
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

Firebase CLI 15 needs JDK 21 or newer. This workstation currently has JDK 17 only, so the Auth Emulator has **not** been started or phone connectivity tested. Once JDK 21 is installed, point this terminal at it without changing Android's JDK 17 build configuration:

```powershell
$env:JAVA_HOME = '<path-to-jdk-21>'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
Set-Location C:\ven-app
firebase.cmd emulators:start --only auth,firestore --project ven-app-eefd2 --config firebase.phone.json
```

Then select **VEN APP (Firebase emulators on phone)** in VS Code. Configure Windows Firewall to allow emulator access only on the **Private** profile, and only while using a trusted network. Never expose emulator ports on a public network. The regular loopback-only emulator config is unchanged.

The local profile uses Auth port `9099` and Firestore port `8080`. It does not start Functions or Storage and does not deploy rules, indexes, or data.

## Debug: local Django API (optional legacy path)

Debug builds can still use the existing Django admin API when an owner-operated development server is running:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

From a physical phone, use a reachable private LAN address instead of loopback. Do not use this option in release builds. The source defines `POST /api/admin/login/`, `POST /api/admin/logout/`, and `GET /api/admin/dashboard/` in [news/urls.py](./news/urls.py); the handler authenticates active Django superadmins and issues expiring opaque sessions in [news/views.py](./news/views.py). This confirms local source behavior only, not a deployed HTTPS API. No production API URL has been verified.

## Production / release

The release build uses Firebase Authentication configured for the existing Firebase project. No `API_BASE_URL`, admin credential, API secret, or emulator host should be supplied:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter build appbundle --release
```

The Firebase Admin sign-in path requires:

1. Email/Password Authentication to be enabled in the Firebase Console.
2. The account to have a trusted Firebase `role` custom claim of `superadmin` or `editor`.
3. The matching `adminRoles/{uid}` Firestore document to have the same role.
4. Production Firestore rules to match the checked-in rules and independently enforce those claims and records for every protected read/write.

The client refreshes the Firebase ID token, verifies its role claim and matching role record before opening the dashboard, and signs out an account that fails the role check. It cannot grant claims or write role records. Firestore rules remain the server-side access control, not the Flutter screen.

## Spark plan limitations and blocked features

Firebase Auth sign-in may be used on Spark if its provider is enabled, but existing admin role provisioning is not available from client code. The repository has Firebase Functions source for role management and admin operations; deploying callable Cloud Functions requires an eligible billing plan and is not part of this Spark-only setup. No Functions deployment, custom-claim provisioning, or first-admin bootstrap is performed here.

Consequently, a production admin can sign in only if trusted role claims and the corresponding Firestore record already exist. Their existence is unverified. If no pre-provisioned admin exists, production admin access remains safely blocked.

The checked-in rules deny client writes to `adminRoles`, news, categories, and tags. The Spark client also explicitly blocks publish/edit/delete, image upload/processing, feedback moderation, and notification-sending operations that require trusted server-side functionality. Admin dashboard metrics are unavailable; read-only data is available only where the rules permit it. Do not weaken rules to make these operations appear to work.

## Verification commands

```powershell
Set-Location C:\ven-app\flutter_integration
flutter test test\app_config_test.dart test\firebase_admin_auth_gateway_test.dart test\admin_auth_service_test.dart
flutter analyze lib\config\app_config.dart lib\services\admin_auth_service.dart lib\screens\admin_login_screen.dart lib\screens\admin_dashboard_screen.dart
```

The gateway tests use mocked Firebase identity and role data; they do not contact production Firebase or prove a real emulator/device connection. The Firestore rules suite is in `firebase/rules_tests`; it requires running Auth, Firestore, and Storage emulators.
