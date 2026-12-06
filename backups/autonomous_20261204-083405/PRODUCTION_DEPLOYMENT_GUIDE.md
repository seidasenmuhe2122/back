# VEN APP — Production Deployment Guide

**Status:** Evidence-based local preparation; not approved for deployment.

## 2026-12-03 deployment gate

- Flutter analysis/tests and signed artifacts: BLOCKED until a compatible SDK
  and Android SDK are available.
- A valid upload key and configured key properties were found in the separate
  `C:\VEN-APP` worktree. The signed historical AAB verifies against that key;
  its match to the Play Console remains an owner check. Do not copy or replace
  the key. No artifact was built from the active source in this pass.
- Local Django verification: PASS (209 tests).
- Firestore local authorization: PASS (12/12).
- No live Firestore rules or indexes were deployed.
- No live Render environment or Django deployment was changed.

## Verified local results

- Django `manage.py check`: PASS.
- Django migration drift: PASS.
- Python dependency check: PASS.
- Firestore Rules Emulator: 12/12 PASS.
- Emulator runtime npm audit: 0 vulnerabilities.
- Development static asset route and production database guards: 3 focused Django tests PASS.

## Mandatory owner actions

1. Configure and verify `DJANGO_SECRET_KEY`, `DJANGO_ALLOWED_HOSTS`, and a non-SQLite `DATABASE_URL` for production.
2. Configure Render secret `FIREBASE_SERVICE_ACCOUNT_JSON` for project `ven-app-eefd2`; do not expose or commit it.
3. Authenticate Firebase CLI only with an authorized account, inspect the live rules and roles, and obtain explicit approval before deployment.
4. Deploy Firestore rules and indexes only after authenticated review and owner authorization.
5. Preserve the existing Android signing key and `android/key.properties`; do not create or replace it.
6. Complete Firebase Auth provider, custom claim, App Check, and live FCM verification.
7. Complete Play Console declarations, store assets, privacy URL, account-deletion requirements, and closed-testing prerequisites.

## Deployment boundary

Do not deploy Firestore rules, publish Hosting, change Firebase Auth, modify production roles or records, deploy Django/Render changes, or publish Android artifacts until owner approval is given.
