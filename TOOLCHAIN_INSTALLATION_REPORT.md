# VEN APP Toolchain Installation Report

**Date:** 2026-12-04

## Flutter

- Official stable metadata: Flutter 3.50.1 / Dart 3.14.0.
- Official archive: `flutter_windows_3.50.1-stable.zip`.
- Official SHA-256 metadata: `33c1e3d4dd08f1136ddb9c7976cfd2b0ab20296f1565b78ba176a4cbb4e140eb`.
- Computed SHA-256: `33c1e3d4dd08f1136ddb9c7976cfd2b0ab20296f1565b78ba176a4cbb4e140eb`.
- Extraction: `C:\VEN_SDK\flutter\flutter`.
- Existing `C:\flutter`: not overwritten.
- Flutter version: PASS, Flutter 3.50.1 stable.
- Dart version: PASS, Dart 3.14.0 stable.
- `flutter pub get`: BLOCKED, SDK package-tree/launcher inconsistency prevented a conclusive successful exit.
- `flutter analyze`: NOT RUN conclusively.
- `flutter test`: NOT RUN conclusively.

## Git

- Installed from official winget package: Git.Git.
- Executable: `C:\Program Files\Git\bin\git.exe`.
- Repository status was read only for `C:\VEN-APP`; no reset, clean, rewrite, or commit was performed.

## Java

- Existing Java: Java 27.0.1.0.3.
- Required project Java/Kotlin target: Java 17.
- JDK 17 official Temurin download: BLOCKED; no complete verified JDK archive was extracted.

## Android

- Android SDK: NOT VERIFIED.
- Android platform 36: NOT INSTALLED/VERIFIED.
- Android build-tools 36: NOT INSTALLED/VERIFIED.
- ADB: NOT VERIFIED.
- Android command-line-tools official archive: NOT VERIFIED.
- A device: NOT VERIFIED/NO ADB detected.

## npm and Firebase emulator

- Firebase CLI: 15.38.0.
- Local Firestore emulator: started on `127.0.0.1:8080` for tests and stopped after completion.
- Production npm audit: PASS, 0 vulnerabilities.
- Full npm audit: FAIL, 10 unresolved development findings.
