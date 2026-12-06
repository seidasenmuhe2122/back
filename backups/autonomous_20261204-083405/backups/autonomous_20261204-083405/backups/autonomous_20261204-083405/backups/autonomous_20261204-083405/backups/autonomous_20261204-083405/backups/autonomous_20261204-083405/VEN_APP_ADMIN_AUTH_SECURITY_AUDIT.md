# VEN APP Admin Authentication Security Audit

## Scope and evidence

This audit covers Flutter's Admin Login and Dashboard, Firebase Auth/Firestore integration, client admin content services, checked-in Firestore and Storage rules, Firebase Functions source, and available tests. It does not establish deployed Firebase Console state or production behavior.

The repository includes client configuration for Firebase project `ven-app-eefd2`, Firebase Auth/Firestore SDKs, and rules/functions source. These source artifacts do not confirm the live Auth provider setting, deployed rules, admin accounts, claims, or service availability. No production sign-in or admin operation was attempted.

## Authentication and role checks

- Release builds select Firebase rather than the legacy Django `API_BASE_URL` branch. Debug builds only select Firebase when the Auth Emulator flag is explicitly enabled; release builds cannot enable emulator mode.
- The Firebase gateway refreshes the ID token and accepts only `superadmin` or `editor` claims that match the corresponding `adminRoles/{uid}` document. Missing, unsupported, stale, or mismatched roles are denied; a denied sign-in is signed out.
- Firebase-managed identity tokens remain in the Firebase SDK. The separate secure token store is used only by the optional debug Django API path.
- Firebase role assignment is not available to the Flutter client. The checked-in Firestore rules deny client writes to `adminRoles`.
- Firestore news/category/tag writes are denied to all mobile clients. Admin role checks in the rules require both the trusted token claim and matching Firestore role document.
- Storage rules require the same claim/record check for protected image access. The current Spark client blocks upload and processing workflows.
- Firebase Functions source contains trusted role-management and admin operations, but no deployment is performed or verified. Cloud Functions deployment is unavailable to the declared Spark-only plan without an eligible billing change.

## Findings

| Area | Result | Evidence / limitation |
|---|---|---|
| Client role escalation | **PASS (source)** | Firestore role writes are denied; client code only reads and compares server-managed claims/records. |
| Protected Firestore mutation | **PASS (source)** | Rules deny news/category/tag writes; client admin content mutation methods fail closed. |
| Release emulator isolation | **PASS (source/tests)** | Emulator activation is gated by debug mode and an explicit flag; pure configuration tests cover release gating. |
| Credentials and tokens | **PASS (source)** | No default admin credentials or role assignment are embedded; Firebase tokens use SDK-managed storage, legacy API tokens use secure storage. |
| Firebase Email/Password provider enabled | **NEEDS VERIFICATION** | Firebase Console state is not available in this repository. |
| Existing production admin claim and role document | **NEEDS VERIFICATION** | No production identity or role data was inspected or modified. |
| Trusted role provisioning on Spark | **BLOCKED** | No deployed Spark-compatible trusted claim-provisioning service is available here. Do not self-assign claims in the app. |
| Production admin login | **NEEDS VERIFICATION / BLOCKED** | Auth provider and pre-provisioned admin role must be verified before an actual production login can succeed. |
| Admin content writes, moderation, notifications, image processing, dashboard metrics | **BLOCKED on current Spark client** | These operations need trusted server-side functionality, which the app intentionally does not emulate with direct client writes. |
| Deployed Firestore/Storage rules and App Check enforcement | **NEEDS VERIFICATION** | The audit reviewed repository rules/runtime code, not live project configuration. |

## Required owner verification

1. In the Firebase Console for `ven-app-eefd2`, verify that the intended Email/Password sign-in provider is enabled. Do not share passwords or service credentials.
2. Have the project owner verify, through a trusted administrative process, whether any intended admin already has the correct custom claim and matching `adminRoles/{uid}` record. Do not add/change production claims as part of this audit.
3. Confirm deployed Firestore and Storage rules match the reviewed files, and verify App Check enforcement separately.
4. If there is no pre-provisioned role, keep admin access blocked. Any future role provisioning must be performed by a trusted server/administrator and independently validated in rules. Enabling Cloud Functions or other billing-linked services requires separate explicit approval.

## Tests and operational limitations

Flutter unit tests mock identity and role repositories and cover authorization, invalid credentials, emulator/network errors, token refresh, expiry, role mismatch, and release emulator isolation. They do not connect to production Firebase.

Latest local validation: the full Flutter test suite passed **84 tests**, and the focused auth/configuration suite passed **27 tests**. `flutter analyze lib test` and `node --check firebase/rules_tests/rules.test.cjs` passed. A whole-project `flutter analyze` still reports two errors in the unrelated `integration_test/direct_access_smoke_test.dart` at line 14; that file was not changed for this work.

The Firestore rules tests use the Firebase Emulator Suite and verify client role-write denial, protected content writes, and stale-role revocation. They could not be run on this workstation because Firebase CLI 15 requires JDK 21+, while only JDK 17 is installed. No Android emulator or physical-phone Firebase connection is claimed.

No deployment, production-data change, billing-plan change, admin account creation, claim assignment, commit, or push was performed.
