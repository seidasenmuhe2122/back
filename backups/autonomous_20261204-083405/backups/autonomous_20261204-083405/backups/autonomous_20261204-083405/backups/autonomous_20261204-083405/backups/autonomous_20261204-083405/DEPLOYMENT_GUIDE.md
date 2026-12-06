# VEN APP — Deployment Guide

## Local verification

1. Install Flutter with Dart >=3.13.
2. Run `flutter pub get`, `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, and `flutter test`.
3. Install Django requirements in `.venv` and run `python manage.py check`, `python manage.py test`, and migration drift checks.
4. Run `firebase emulators:exec --project ven-app-eefd2 --only firestore "npm --prefix firestore-tests test"`.

## Owner-controlled deployment gates

- Firebase Console access is required to review and deploy rules/indexes.
- Render secrets must be configured privately for the notification gateway.
- Android signing must use the existing owner-controlled upload key.
- iOS signing requires macOS/Xcode and owner credentials.
- No production migration, production notification, or Play submission may occur without explicit owner authorization.
