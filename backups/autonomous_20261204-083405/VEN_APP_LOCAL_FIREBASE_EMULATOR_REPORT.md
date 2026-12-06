# VEN APP Local Firebase Auth Emulator Report

**Date:** 2026-11-01  
**Project identifier:** `ven-app-eefd2` (emulator only)  
**Scope:** Local Auth Emulator preparation. No live Firebase authentication, Console access, deployments, billing, or production data.

## Result

The existing `firebase.json` was inspected and extended without replacing its existing Firestore or Storage rule paths. It now contains:

- Auth Emulator: `127.0.0.1:9099`
- Emulator UI: `127.0.0.1:4000`, loopback only
- `singleProjectMode: true`
- Firestore/Storage emulator services are not configured or started.

The JSON parsed successfully, and both existing rules paths were verified retained. There is no `.firebaserc`; the project ID must be supplied explicitly with `--project ven-app-eefd2`. The app's Firebase Android configuration identifies project `ven-app-eefd2` and application ID `com.venapp.app`.

**The Auth Emulator was started and health-checked successfully.** After approval, `npm.cmd install --global firebase-tools` completed with exit 0; `firebase.cmd --version` reported 15.34.2. The CLI warned that `superstatic@10.0.0` supports Node 20/22/24, while the installed Node.js is 26.13.0, but the CLI and emulator ran successfully. The emulator started with `--only auth --project ven-app-eefd2`, bound to `127.0.0.1:9099`, and returned HTTP 200 from its local configuration endpoint. The Emulator UI was loopback-bound at `127.0.0.1:4000`. The CLI printed its unauthenticated-use warning; no `firebase login` was run.

Real Auth Emulator REST tests passed registration, sign-in, invalid password, duplicate registration, email verification request/action, password-reset request/action, reset-password sign-in, and emulator ID-token lookup. An isolated local Django WSGI integration also verified an emulator-issued token and account-link outcomes. The Auth Emulator was stopped after testing; no export was requested. No live Firebase Authentication, Console, production data, billing, or deployment was accessed. The Flutter SDK itself was not run against the emulator because no Android device/emulator is installed; its separate mocked tests remain distinct.

## Environment inventory

| Component | Observed state |
|---|---|
| Firebase CLI | 15.34.2, installed per-user through the official npm package after approval. |
| Node.js | v26.13.0. |
| npm | v11.20.0 via `npm.cmd`; invoking `npm` resolves to a PowerShell script blocked by the current execution policy. |
| Firebase project alias | `.firebaserc` absent; CLI command will pass the emulator project ID explicitly. |
| Firebase configuration before this task | `firebase.json` had Firestore and Storage rules only; no emulator section. |
| Existing Flutter Firebase initialization | Firebase Core/Messaging initialized by existing notification service; Firebase Auth pilot is separately gated. |
| Flutter pilot default | Off unless `FIREBASE_AUTH_PILOT_ENABLED=true`; forcibly off in release mode. |
| Emulator binding | Auth and UI configured to loopback. |
| Live Firebase | NOT ACCESSED. |
| Auth Emulator REST and Django Admin SDK integration | PASS; no Firebase service-account credentials used. |
| Flutter native client / Android device | NOT RUN; no Android emulator or device available. |

## Safe local start command

From `C:\ven-app`, using the installed CLI:

```powershell
firebase.cmd emulators:start --only auth --project ven-app-eefd2
```

Only the Auth Emulator is selected. The existing Firestore and Storage rule paths remain in the file; neither emulator is started by this command. Use the actual project ID only as the local emulator identifier. Do not log in or run commands that contact/deploy live project services.

## CLI installation blocker and official options

The Firebase CLI was absent initially. Node.js v26.13.0 and npm v11.20.0 were available. After explicit approval, the official npm installation method was run:

- `npm.cmd install --global firebase-tools` — exit 0; 620 packages added/changed.
- `firebase.cmd --version` — `15.34.2`.

The earlier official standalone binary download failed its version check with `Pkg: Error reading from file.` and was removed. npm emitted an engine warning that `superstatic@10.0.0` supports Node `20 || 22 || 24`; installed Node is v26.13.0. The CLI nevertheless passed its version check and ran the Auth Emulator. Do not run `firebase login` for this emulator-only task. Official installation instructions: <https://firebase.google.com/docs/cli>.

The original PowerShell download commands were:

```powershell
New-Item -ItemType Directory -Force -Path "$env:LOCALAPPDATA\Firebase"
Invoke-WebRequest `
  -Uri 'https://firebase.tools/bin/win/instant/latest' `
  -OutFile "$env:LOCALAPPDATA\Firebase\firebase.exe"
& "$env:LOCALAPPDATA\Firebase\firebase.exe" --version
```

PowerShell's normal HTTPS certificate validation must remain enabled. Do not pipe a downloaded script to a shell, disable TLS validation, or run `firebase login` for this emulator-only task. Emulator prerequisites and ports: <https://firebase.google.com/docs/emulator-suite/install_and_configure>.

The installation command used after approval was:

```powershell
npm.cmd install --global firebase-tools
```

## Related local Django verification

A temporary SQLite database and test-only account were used with a local WSGI server on `127.0.0.1`. The Django Admin SDK was configured only with `FIREBASE_PROJECT_ID=ven-app-eefd2` and `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`; no service-account JSON was set.

- Django login: PASS, HTTP 200.
- Anonymous account link: rejected, HTTP 403.
- Mock-verified matching email with Django token: PASS; existing user ID, role, and permissions remained unchanged.
- Mock unverified email: rejected, HTTP 403.
- Mock email mismatch: rejected, HTTP 409.

Those earlier HTTP checks used a mocked Firebase verifier. A separate actual-emulator HTTP run then passed: Admin SDK token verification; Django login (200); anonymous link rejection (403); verified matching-email link (200); unverified-email rejection (403); email mismatch (409); invalid-token rejection (401); and preservation of the Django user ID, role, staff flag, and permissions. That run used a separate temporary SQLite database and test accounts, then removed the database.

The current checkout's `manage.py` selects `myapp.settings`; without `DATABASE_URL`, that setting uses the repository's `db.sqlite3`. The real integration used an explicit temporary `DATABASE_URL`, not the repository database. `news.firebase_auth` now permits credential-free Admin Auth verification only when the emulator host is exactly `127.0.0.1:9099` and the project ID is exactly `ven-app-eefd2`; a remote host or different project fails closed. Outside that emulator mode, the existing service-account requirement remains unchanged.

## Next safe action

The CLI/emulator and actual Django token integration are verified. Next, install the supported Android JDK/SDK components after approval, then build and test the Flutter client on an Android emulator. A successful REST/Django emulator test does not prove that the Flutter Firebase SDK connected on-device.
