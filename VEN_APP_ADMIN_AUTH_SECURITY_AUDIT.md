# VEN APP Admin Authentication Security Audit

## Scope and evidence

This audit covers Flutter's Admin Login and Dashboard, Firebase Auth/Firestore integration, client admin services, the checked-in Firestore rules, the Render notification gateway, and available tests. It does not establish deployed Firebase Console state or production behavior.

The repository includes client configuration for Firebase project `ven-app-eefd2`, Firebase Auth/Firestore SDKs, Firestore rules, and a Django/Render notification gateway. These source artifacts do not confirm the live Auth provider setting, deployed rules, admin accounts, claims, or service availability. No production sign-in or admin operation was attempted.

## Authentication and role checks

- Release builds select Firebase rather than the legacy Django `API_BASE_URL` branch. Debug builds only select Firebase when the Auth Emulator flag is explicitly enabled; release builds cannot enable emulator mode.
- The Firebase gateway refreshes the ID token and accepts only `superadmin` or `editor` claims that match the corresponding `adminRoles/{uid}` document. Missing, unsupported, stale, or mismatched roles are denied; a denied sign-in is signed out.
- Firebase-managed identity tokens remain in the Firebase SDK. The separate secure token store is used only by the optional debug Django API path.
- Firebase role assignment is not available to the Flutter client. The checked-in Firestore rules deny client writes to `adminRoles`.
- Firestore news/category/tag/announcement writes are allowed only for a verified admin whose trusted token claim matches the `adminRoles/{uid}` document. Destructive operations are further restricted to Super Admin.
- The client and existing backend treat an omitted role-document `active` field as active. The checked-in rules now use the same default; an explicit `active: false` remains denied.
- Push delivery is routed through the Render notification gateway, which independently validates the Firebase token and role document. Its production configuration has not been verified.

## Findings

| Area | Result | Evidence / limitation |
|---|---|---|
| Client role escalation | **PASS (source)** | Firestore role writes are denied; client code only reads and compares server-managed claims/records. |
| Protected Firestore mutation | **PASS (source/emulator)** | Admin writes to categories, draft news, and announcements pass for a matching verified editor; ordinary users and explicitly inactive roles remain denied. |
| Release emulator isolation | **PASS (source/tests)** | Emulator activation is gated by debug mode and an explicit flag; pure configuration tests cover release gating. |
| Credentials and tokens | **PASS (source)** | No default admin credentials or role assignment are embedded; Firebase tokens use SDK-managed storage, legacy API tokens use secure storage. |
| Firebase Email/Password provider enabled | **NEEDS VERIFICATION** | Firebase Console state is not available in this repository. |
| Existing production admin claim and role document | **NEEDS VERIFICATION** | No production identity or role data was inspected or modified. |
| Trusted role provisioning on Spark | **BLOCKED** | No deployed Spark-compatible trusted claim-provisioning service is available here. Do not self-assign claims in the app. |
| Production admin login / dashboard read | **PASS (device)** | The existing Samsung session displayed `superadmin` and successfully loaded protected Firestore dashboard queries. The underlying token claim and role document were not independently inspected. |
| Admin dashboard/content/announcement/feedback actions | **PARTIAL PASS** | Emulator suite passed 14 tests; production rules and required indexes are deployed; dashboard and read-only content/category/tag screens loaded on the connected phone. Production writes, publication, moderation, and push remain untested. |
| Push delivery | **NEEDS VERIFICATION** | The Flutter client calls the Render gateway; endpoint configuration, production credentials, and delivery have not been tested. |
| Deployed Firestore rules and indexes / App Check enforcement | **PARTIAL PASS** | Rules and the required dashboard indexes were deployed and verified in `ven-app-eefd2`; live App Check enforcement was not independently inspected. |

## Required owner verification

1. In the Firebase Console for `ven-app-eefd2`, verify that the intended Email/Password sign-in provider is enabled. Do not share passwords or service credentials.
2. Have the project owner verify, through a trusted administrative process, whether any intended admin already has the correct custom claim and matching `adminRoles/{uid}` record. Do not add/change production claims as part of this audit.
3. Confirm deployed Firestore rules match the reviewed file, and verify App Check enforcement separately.
4. Review and deploy the checked-in Firestore rules through the owner's approved process. If there is no pre-provisioned role, keep admin access blocked; claims and role documents must be provisioned by a trusted administrator, never by the client.
5. Verify the configured Render notification endpoint and its Firebase Admin credentials before attempting a real push notification.

## Tests and operational limitations

Flutter unit tests mock identity and role repositories and cover authorization, invalid credentials, emulator/network errors, token refresh, expiry, role mismatch, and release emulator isolation. They do not connect to production Firebase.

Previously recorded local validation: the full Flutter test suite passed **84 tests**, and the focused auth/configuration suite passed **27 tests**. `flutter analyze lib test` passed. A whole-project `flutter analyze` still reports two errors in the unrelated `integration_test/direct_access_smoke_test.dart` at line 14; that file was not changed for this work.

The Firestore rules tests use the Firebase Emulator Suite. The latest run completed with **14 passing tests**, including the optional `active` field case and the explicit inactive-role denial. After owner authorization, Firestore rules and indexes were deployed to `ven-app-eefd2`; both required dashboard indexes report `READY`. The connected phone loaded the dashboard and read-only content/category/tag screens. No production content changes, publication, moderation, or push delivery are claimed.

Only the authorized Firestore rules and index deployments were performed. No production-data change, billing-plan change, admin account creation, claim assignment, commit, or push was performed.
