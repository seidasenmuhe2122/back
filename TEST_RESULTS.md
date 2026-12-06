# VEN APP — Test Results

## Continuation update — 2026-12-03

| Check | Result | Evidence |
|---|---|---|
| Firebase account-link tests | PASS | `manage.py test news.tests.FirebaseIdentityLinkTests`; 16 tests, 20.146s, OK |
| Account linking live Firebase token | NOT RUN | Tests mock Firebase Admin verification |
| Flutter SDK acquisition | IN PROGRESS | Official stable 3.50.1 archive being fetched using byte ranges; incomplete transfer is not executable |
| Flutter pub get/analyze/test | NOT RUN | Waiting for archive checksum verification and extraction |
| Android signing material | PARTIAL | Configured JKS and private-key alias validated using keytool; candidate is in the independent worktree |
| Android SDK/ADB | BLOCKED | No Android SDK root, SDK manager, platform-tools, or ADB found |
| Signed APK/AAB | NOT RUN | Flutter/Android toolchains are incomplete; Play certificate match unverified |
| npm non-breaking fix preview | PASS — no changes available | `npm audit fix --dry-run --json`: `add=0`, `change=0`, `remove=0` |
| npm full audit | FAIL — 10 findings remain | Includes gRPC, diff, glob, minimatch, and serialize-javascript advisories |

The full npm audit reports 1 low, 3 moderate, and 6 high severity findings.
The installed dependency tree is `firebase@11.10.0` ->
`@firebase/firestore@4.8.0` -> `@grpc/grpc-js@1.9.16`, and
`mocha@11.8.0` -> vulnerable transitive versions of diff/glob/minimatch/
serialize-javascript. The direct dependency ranges do not admit patched
versions without changing major versions or overriding supported ranges; no
force or override was applied.

## 2026-12-03 executed evidence

| Check | Command/result | Status |
|---|---|---|
| Django system check | `python manage.py check` | PASS |
| Django migrations | `python manage.py makemigrations --check --dry-run` | PASS |
| Django suite | `python manage.py test` — 209 tests | PASS |
| Python packages | `python -m pip check` | PASS |
| Firestore rules suite | Firebase emulator plus `npm test` — 12 tests | PASS |
| npm production audit | `npm audit --omit=dev` | PASS — 0 vulnerabilities |
| npm full audit | `npm audit` | FAIL — 10 dev-toolchain findings |
| Flutter pub get/analyze/test | Not executable | BLOCKED |
| Android signed APK/AAB | No signing configuration | BLOCKED |
| ADB smoke test | No ADB/device | BLOCKED |

The Firestore suite used only the local emulator on `127.0.0.1:8080`.
No live Firebase data was read or modified.

| Check | Result | Evidence |
|---|---|---|
| Django system check | PASS | `manage.py check`: 0 issues |
| Django migration drift | PASS | `makemigrations --check --dry-run`: no changes |
| Python package consistency | PASS | `pip check`: no broken requirements |
| Python compileall | PASS | Accounts, project, and news sources compiled |
| Django test suite | PARTIAL / NOT FULLY RERUN | Prior run found 209 tests with 2 failures and 1 error; the 3 focused cases were rerun and passed after fixes. The complete rerun was not executed due to shell denial. |
| Firestore Rules Emulator | PASS | 12/12 rules tests passing |
| JSON and Node syntax | PASS | `firebase.json`, indexes, package manifest, and rules test syntax |
| Emulator npm runtime audit | PASS | `npm audit --omit=dev`: 0 vulnerabilities |
| Full emulator npm audit | FAIL (findings) | 10 dev-tool findings; breaking-force fix not applied |
| Flutter analyze/tests | BLOCKED | Existing Dart SDK 3.3 is below the project minimum; separate SDK extraction was denied |
| Android release build | BLOCKED | Flutter/compatible Dart and owner signing setup unavailable |
| iOS build | BLOCKED | Requires macOS/Xcode and owner signing |
| Live FCM/device tests | BLOCKED | No credentials, owner approval, or connected device |

## 2026-12-04 actual execution evidence

| Check | Actual result | Status |
|---|---|---|
| Flutter 3.50.1 archive SHA-256 | `33c1e3d4dd08f1136ddb9c7976cfd2b0ab20296f1565b78ba176a4cbb4e140eb` | PASS |
| Flutter version | 3.50.1 stable; framework `ae9b586f34`; official SDK extracted under `C:\VEN_SDK` | PASS |
| Dart version | `dart.bat --version`: Dart SDK 3.14.0 stable | PASS |
| Flutter pub get | The SDK package tree was inconsistent during launcher validation; no successful exit was captured | BLOCKED |
| Flutter analyze | NOT RUN conclusively; blocked by `flutter pub get`/SDK launcher state | NOT RUN |
| Flutter test | NOT RUN conclusively; blocked by SDK launcher state | NOT RUN |
| Account-link regressions | `manage.py test news.tests.FirebaseIdentityLinkTests`: 16 tests, 22.743s, OK | PASS |
| Django system check | `manage.py check`: 0 issues | PASS |
| Django migration drift | `makemigrations --check --dry-run`: no changes detected | PASS |
| Django suite | `manage.py test`: 209 tests, 345.823s, OK | PASS |
| Firestore emulator suite | `npm test`: 12 passing, 10s and 12 passing, 3s after audit fix attempt | PASS |
| npm runtime audit | `npm audit --omit=dev`: 0 vulnerabilities | PASS |
| npm full audit | 10 vulnerabilities: 1 low, 3 moderate, 6 high | FAIL unresolved |
| Android build tools | Java 27 present; JDK 17 and Android SDK 36 command-line setup not verified | BLOCKED |
| Release signing/APK/AAB | No active key.properties or keystore in `C:\VEN_APP`; no artifacts built | BLOCKED |
| ADB/device | No ADB executable or connected device detected | BLOCKED |
