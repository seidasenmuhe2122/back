# VEN APP — Privacy, Account Deletion and Policy Requirements

**Status:** Implementation and submission requirements; not a privacy policy or legal opinion.
**Audit date (local):** 2026-11-05

## Privacy policy

**BLOCKED — no verified public policy URL is available.** The owner reports that an official website is not available yet.

Observed app behavior:

- Settings has a Privacy Policy link that opens in an external browser. The customer account-deletion link was removed with customer accounts.
- The code builds the privacy URL from `PUBLIC_WEBSITE_URL`, whose source default is `https://ven-app.onrender.com`, and appends `/privacy-policy/`.
- Settings can also show policy text read from remote app settings, but actual content, accuracy, availability and public access were not verified.
- No Play Console listing URL was available to inspect.

Required before submission:

- Owner must provide the official, app-specific HTTPS privacy-policy URL. Do not substitute the source default or invent a URL.
- Verify it is live, globally accessible without a login or geofence, valid HTTPS, standard non-editable web content, and consistent with the final app/SDK and Data Safety disclosures.
- Put the same valid policy link in the app and the Play Store listing, and verify it opens on a fresh install and unauthenticated device.
- Ensure the policy names the actual controller/contact supplied by the owner and explains data categories, collection, use, sharing/service providers, retention, security, rights and contact/deletion request routes as appropriate.
- The developer/owner should obtain any legal review required for the markets in which the app will be offered.

Google Play states a privacy policy is required in the listing and within the app, including for apps that do not access personal/sensitive data or target children. See [Prepare your app for review](https://support.google.com/googleplay/android-developer/answer/9859455?hl=en).

## Account deletion

### Current app behavior — VERIFIED in source

Customer registration, sign-in, profile management and in-app account deletion were removed. Firebase Authentication remains only for protected Admin Login; admins are provisioned outside the app. No customer accounts can be created through the current app interface, and no customer account-deletion action or URL is exposed.

The previous account-deletion implementation and its non-atomic cleanup behavior no longer describe the current app source. Legacy Firebase user profiles, bookmarks, feedback, device records and notification records may still exist in the project; this client change does not delete or migrate them.

### Play requirements — OWNER CONFIRMATION REQUIRED

The owner must confirm with Play Console guidance whether account-deletion declarations/resources are required for the retained admin-only accounts, given that the app itself does not create customer accounts. Do not claim that existing Firebase records or admin accounts are deleted. If an account deletion route is required, define a verified, unauthenticated public resource and a real request/processing/retention path before submission. No such URL is configured or asserted here.

## Data Safety and third-party processing

The app's current explicit data flows include Firebase Authentication for protected admin access, Firestore public content/admin-role reads, device-local bookmarks and caches, and conditional Google Mobile Ads/UMP. Customer feedback submission and FCM runtime code were removed; legacy customer data structures/backend processing may remain. See the [Data Safety worksheet](./PLAY_STORE_DATA_SAFETY_WORKSHEET.md).

Before completing Play Console:

- Confirm the shipped Firebase backend, all production Firebase SDK configuration and deployed Firestore rules; do not infer deployed state from repository rules.
- Review the SDK documentation and final packaged dependency/manifest behavior for Firebase Auth, Firestore, App Check and Google Mobile Ads/UMP. Confirm Firebase Messaging is absent from the final dependency graph.
- Decide which data is collected/shared, the purposes, optionality, processors, retention and deletion behavior. Distinguish device-only storage from data sent to providers.
- Verify encryption in transit and at rest for each relevant flow and stored location. Code shows secure storage for auth/token values and uses Firebase/HTTPS paths; this does not verify all SDK caches or server-side encryption configuration.
- Reconcile ad declaration and data disclosures with the exact release build defines, remote ad settings, ad account and ad network behavior.
- Include all third-party SDK practices and ensure the privacy policy and store declarations are consistent.

Google Play requires Data Safety disclosure for apps on closed, open and production tracks; internal-testing-only apps are exempt from the Data Safety section, but the policy/privacy-policy and other applicable requirements still need review. See [Data safety form requirements](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en).

## Owner-supplied controller and support information

The following are owner-supplied and were not independently legally verified:

- Legal owner / Data Controller: Seid Asen Muhe
- Country: Ethiopia
- Support email: `xiosnipers12@gmail.com`
- Official website: not available yet

The owner must confirm these details are appropriate for the app's public privacy policy and Play Console contact fields. No additional legal entity, postal address, policy URL or retention claim is invented here.
