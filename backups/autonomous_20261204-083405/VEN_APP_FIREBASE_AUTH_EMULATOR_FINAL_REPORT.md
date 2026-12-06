# VEN APP Firebase Auth Emulator Final Report

**Date:** 2026-11-01  
**Firebase project ID (local emulator):** `ven-app-eefd2`  
**Outcome:** Local emulator validation passed; emulator stopped after tests.

## Safety and configuration

- Used only Firebase Auth Emulator at `127.0.0.1:9099`; emulator health/config endpoint returned HTTP 200.
- Emulator UI was configured at `127.0.0.1:4000`.
- Firebase CLI 15.34.2 was used without `firebase login`; it displayed an unauthenticated notice, as expected.
- No `firebase deploy`, production Console operation, billing change, or live Firebase Auth access occurred.
- Emulator test addresses used the reserved `.test` domain. Django HTTP integration used an isolated temporary SQLite database, removed after testing.
- Password reset invalidated the earlier ID token for one REST test account, so deleting that account with the old token was rejected. The emulator was stopped without exporting its in-memory state, discarding the local-only test identity. No remote account was involved.

## Pilot behavior confirmed

Source and mocked tests confirm the pilot defaults OFF unless `FIREBASE_AUTH_PILOT_ENABLED=true` is explicitly supplied and is forcibly disabled in `kReleaseMode`. The service rejects unconfigured/live Firebase and non-local Django targets rather than silently falling back to production. Django remains authoritative for identity, roles, permissions, and application access.

## Test outcomes

| Test | Result |
|---|---|
| Flutter `test\firebase_auth_pilot_service_test.dart` | PASS, 15 tests |
| Django `news.tests.FirebaseIdentityLinkTests` | PASS, 16 tests |
| Auth Emulator REST sign-up/sign-in | PASS |
| Duplicate account and invalid password rejection | PASS |
| Email verification request and action code | PASS |
| Password reset request/action and subsequent sign-in | PASS |
| Real emulator ID token to local Django endpoint | PASS on isolated temporary SQLite |
| Anonymous account-link request | Rejected (HTTP 403) |
| Successful verified matching account link | PASS |
| Existing Django user ID, role, staff status, permissions | Preserved |
| Emulator shutdown | PASS; ports 9099, 4000, 4400 and 4500 no longer listening |

Flutter pilot tests use mocked Firebase and HTTP gateways; no Android/iOS device was available for native Firebase SDK testing. Real REST and Django validation do not substitute for native mobile-device validation.

No service-account credential was accessed. The test did not use or modify the repository database. No production users or database were accessed.
