# Firebase Spark quota monitoring

## Owner constraint

VEN APP must remain on Firebase Spark. Do not link billing, enable Blaze, or
rely on paid Firebase/Google Cloud services. This replaces earlier
Blaze-oriented cost guidance.

## Spark features used by the app

- Firebase Authentication for email/password accounts.
- Cloud Firestore for app-managed profiles, bookmarks, preferences, feedback,
  and published content.
- Firebase Cloud Messaging client SDK for receiving notifications.
- Firebase App Check where configured; its quotas vary by attestation provider.

The current Firebase pricing page lists these Standard Cloud Firestore Spark
limits: 1 GiB stored data, 50,000 document reads/day, 20,000 writes/day,
20,000 deletes/day, and 10 GiB/month network egress. Firebase Authentication
currently documents Spark email-auth limits including 100 new account
creations/hour/IP, 1,000 verification emails/day, and 150 password-reset
emails/day. Phone/SMS verification is Blaze-only. The pricing table's
50,000-MAU no-cost entry is for Authentication with Identity Platform; the
live project's exact Auth configuration is not verified, so do not treat that
number as a confirmed project capacity. FCM is listed as no-cost. Limits and
pricing can change; confirm them in official Firebase documentation before
release.

## Not available under this constraint

- Cloud Functions deployment requires Blaze.
- Cloud Storage buckets are not accessible on Spark; bucket API requests can
  return 402/403.
- Automated privileged operations and server-side FCM sends have no trusted
  production runtime in the approved architecture. Never substitute client
  credentials or expose server keys.

## Operational cautions

- Monitor Spark quotas in Firebase Console. The app does not enforce a
  project-wide quota and emulator tests do not measure production usage.
- Account cleanup performs paginated reads and Firestore deletes. Quota or
  connectivity failures can leave deletion incomplete; the app reports this
  and requires retry. Cleanup is not atomic.
- Firestore data and public image URLs must stay within the approved services;
  never store large image payloads in Firestore as a Storage replacement.
- Budget alerts are not relevant as a hard cap and must not be used to justify
  a billing upgrade. Do not enable billing for this project.

References:

- [Firebase pricing](https://firebase.google.com/pricing)
- [Firebase Authentication limits](https://firebase.google.com/docs/auth/limits)
- [Cloud Functions plan requirement](https://firebase.google.com/docs/functions/get-started)
- [Cloud Storage Spark restrictions](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)
- [Spark-only architecture and feature matrix](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md)
