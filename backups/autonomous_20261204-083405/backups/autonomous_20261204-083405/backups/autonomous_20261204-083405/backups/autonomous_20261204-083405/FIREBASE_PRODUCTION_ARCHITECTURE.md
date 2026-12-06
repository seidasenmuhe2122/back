# Firebase Production Architecture

> **Superseded owner decision (2026-11-05):** The current target is Spark-only.
> Do not follow the older Blaze, Cloud Storage, Cloud Functions, Render, or
> external-backend target described below. The binding architecture and
> feature limitations are documented in
> [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md).
> This file is retained as historical context.

## Scope
This document consolidates the current source-of-truth architecture for VEN APP as checked into the repository on 2026-11-03.

## Current architecture

- Mobile client: Flutter app under `flutter_integration/`
- Identity/session base: Firebase Auth is wired in the client layer and emulator-tested locally, but no live production Firebase Auth rollout has been completed.
- Backend: Django remains present in `myapp/` and `news/` and is still used for admin and local validation logic.
- Notification transport: Firebase Cloud Messaging is present in source; the application-level token lifecycle and server-side sending logic are prepared, but live delivery is not verified in production.
- Storage: Django media handling remains in the repository; Firebase Storage is planned but not deployed or verified against the live project.
- Database: the repository still contains Django/PostgreSQL-ready configuration and SQLite fallback for local development. Firestore migration is specified but not yet executed against production data.

## Production target

The intended end-state is:

- Flutter app at package ID `com.venapp.app`
- Firebase project `ven-app-eefd2`
- Firebase Authentication for identity
- Firestore for app data and news metadata
- Cloud Storage for article images
- Cloud Messaging for push notifications
- Cloud Functions for trusted admin actions and validation

## What is already implemented locally

- Hardened Django production settings in `myapp/settings.py`
- Health-check endpoint in `myapp/urls.py`
- Firebase Auth pilot and emulator support in Flutter
- Firebase client config copied to Android and iOS native targets
- Security-focused backend tests and upload validation in `news/tests.py`
- Safe production guardrails to reject Render host usage and insecure production settings

## What remains external and owner-controlled

The following items cannot be verified from this workspace alone:

1. Firebase Console billing / Blaze activation
2. Production Firestore and Storage rules deployment
3. Firebase project app registration and provider configuration in the live console
4. Real Android/iOS release signing credentials and certificates
5. Google Play / App Store Connect ownership and metadata
6. Final production API host and domain ownership
7. Production APNs / FCM device verification on real mobile hardware

## Status

This repository is prepared for a Firebase-based production architecture, but it is not yet a verified production deployment. The app remains in a safe local-development and migration-preparation state.
