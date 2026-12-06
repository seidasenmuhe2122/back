# Superseded architecture/migration snapshot

This earlier architecture or phase-audit document has been superseded by the final source implementation and cutover instructions dated 2026-11-30.

Read these authoritative files instead:

- `README.md` — current app architecture and build overview.
- `VEN_APP_FINAL_FIREBASE_CUTOVER.md` — Firestore-first design, legacy migration command, deployment sequence and remaining validation.
- `PRODUCTION_READINESS_AUDIT.md` — exact checks performed and checks still outstanding.

Do not use older staged plans in this file as the current implementation status. The current design is Firebase Spark + Firestore for shared application data, Firebase Hosting for public legal/support pages, and Render/Django only for the protected FCM notification gateway. Firebase Storage, Cloud Functions, Blaze billing, paid databases and other storage providers are not part of this design.
