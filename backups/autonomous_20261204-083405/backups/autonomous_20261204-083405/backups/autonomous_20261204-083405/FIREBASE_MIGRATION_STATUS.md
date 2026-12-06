# Firebase Migration Status

**Architecture:** Firebase Spark only.  
**Overall:** Core Firebase client integrations exist in source; production
configuration and live data are not verified. The app is not fully
production-ready under the current Spark-only decision.

The current implementation and capability limits are documented in
[FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md).
Older migration reports, including
[VEN_APP_FIREBASE_PRODUCTION_MIGRATION.md](./VEN_APP_FIREBASE_PRODUCTION_MIGRATION.md),
record earlier repository states and must not be used as the current
implementation checklist.

## Current status by service

| Capability | Repository status | Remote status / limitation |
|---|---|---|
| Firebase Authentication | Email/password sign-in, registration, profile synchronization, verification, password reset, and self-deletion use the Flutter Firebase Auth SDK in release mode. | Provider settings, email delivery, quotas, live sign-in, and live account flows are unverified. Authentication and Firestore profile creation are separate operations. |
| Firestore | Flutter reads published content and writes owner-scoped profiles, bookmarks, preferences, and one bounded feedback record. Strict rules and indexes are present. | Database contents, deployed rules/indexes, ownership/roles, quotas, and production data are unverified. No deployment or migration was performed. |
| Firestore administration | Existing admins can use protected read-only views when both the trusted token role claim and `adminRoles/{uid}` document authorize them. | Client-side role provisioning, article publishing/moderation, feedback moderation, and other privileged writes are intentionally unavailable on Spark. Never grant roles from the client. |
| Firebase Storage | No release-client upload/download flow is used. Existing image URL fields remain supported. | Storage access is unavailable to Spark projects under current Firebase guidance; uploads and image processing are deferred. Existing URLs work only while their source remains reachable. |
| Firebase Cloud Messaging | The client can request permission, subscribe to topics, receive messages, show foreground notifications, and route notification taps. | Project/APNs/device configuration and live delivery are unverified. Client receipt is not a trusted sending capability. No sender credentials are shipped; automated sending and server-created notification history are unavailable. |
| Account deletion | The client reauthenticates, marks deletion intent, removes known app-managed Firestore documents in batches, then requests Firebase Auth self-deletion. | This is best-effort and non-atomic. Partial cleanup is surfaced for retry; unknown legacy subcollections are not recursively discovered. |
| Analytics / Crashlytics / Remote Config | Not required for the implemented Spark data flows; not part of the current production client behavior. | No telemetry or remote configuration setup was verified. |
| Cloud Functions / Django / other backend | Existing source and emulator configuration remain in the repository; the Spark production client does not invoke Cloud Functions or use Render as a production backend. | No backend deployment, billing change, or external provider is authorized. Privileged features that need a trusted runtime remain deferred. |

## Local verification

- Flutter tests: 111 passed, including Firebase startup recovery and
  notification retry coverage.
- Flutter static analysis: passed with no issues reported after the FCM
  compatibility update and startup recovery changes.
- Firebase Auth, Firestore, and Storage emulator rules tests: 15 passed.
- A signed local Android AAB was rebuilt from the current source
  (`flutter_integration/build/app/outputs/bundle/release/app-release.aab`,
  63,638,450 bytes); signature and archive integrity checks passed. It has
  not been matched against Play Console's upload certificate or uploaded.
- If Firebase initialization fails, the app retains its existing shell and
  cached-content behavior, displays a retryable status banner, and retries
  optional notifications after Firebase recovers.
- Local config references and the Firestore default-deny rule baseline were
  checked. These checks do not prove live Firebase configuration or deployment.

See [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
for the feature-by-feature matrix and test limitations.

## Owner-controlled release gates

1. Verify the Firebase Console project, Spark plan, enabled Auth providers,
   Firestore database, deployed rules/indexes, App Check enforcement, and FCM
   platform configuration. No console access or live setup was verified here.
2. Provide/review approved published content and profile/role data before any
   migration. No production data was read, copied, changed, or deleted.
3. Decide whether the deferred privileged workflows are acceptable. If
   editorial administration, automated push sending, image uploads, or
   moderation are essential, Spark-only cannot safely provide full feature
   parity; do not substitute client-side privileged writes.
4. Complete live-device testing, Play Console signing-certificate comparison,
   privacy/support/account-deletion URLs, store declarations, and submission
   review. The local AAB is not evidence that these gates have passed.

No billing change, deployment, production data operation, commit, or push was
performed.
