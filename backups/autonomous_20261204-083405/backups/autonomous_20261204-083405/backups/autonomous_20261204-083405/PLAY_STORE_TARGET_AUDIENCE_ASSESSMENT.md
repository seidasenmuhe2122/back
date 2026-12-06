# VEN APP — Target Audience and Families Policy Assessment

**Status:** Assessment for owner review; no age group is selected or asserted.
**Audit date (local):** 2026-11-05

## What the reviewed app does

- Primarily presents dynamically supplied news/article content, categories, search and article details.
- Provides device-local bookmarks, reading-size/language settings, text-to-speech and sharing.
- Does not provide customer account creation/sign-in, account deletion, customer feedback submission, or customer notification settings/history. Protected Admin Login remains available to provisioned admins.
- Uses remote article text and image URLs; the editorial content and images can change without an app release.
- Includes admin-facing content/feedback management and image upload screens; these are role-gated in code, but reviewer access/configuration was not tested.
- Has no children-specific onboarding, parental controls, child learning curriculum, child-directed game/reward loop, child social profile, or age gate found in the reviewed app UI/code.
- Existing feedback can be reviewed by admins, but no customer submission interface is present. Users can open the privacy policy and share article links through third-party apps.

## Child-directed signals and limitations

| Evidence | Assessment |
|---|---|
| General news-reading features and standard account/settings UI | Not intrinsically child-directed based on code alone. |
| English and Amharic interface localization | Language availability does not establish a child audience. The actual article corpus and imagery are remote and were not inspected. |
| Android launcher image | Book graphic and “DT” initials; not child-oriented by itself, but it does not visibly match the supplied VEN APP name and needs owner approval. |
| Admin-only sign-in and no customer free-text/account creation | The public reading flow has no customer profile or free-text submission surface. Admin credentials are restricted to provisioned administrators. |
| External sharing and optional AdMob integration | Additional external-service/advertising exposure if children are in target groups. No neutral age screen or child-directed ad treatment was found. |
| Dynamic news articles and remote images | Global suitability and possible child appeal cannot be determined from static code; editorial review and actual content samples are required. |

**Finding:** The code does not establish that VEN APP is genuinely designed for children, nor does it establish that children are excluded from the intended audience. The earlier “all ages” statement is not sufficient evidence to select child age brackets.

## Recommended owner decision

1. **General/adult news product:** assess an **18+ only** selection if the owner confirms the app is not designed or promoted for children. This is a product-owner choice, not a verified fact or legal recommendation.
2. **Teen and adult mixed audience:** include only the 13–15 and/or 16–17 age bands the owner actually intends and has reviewed, alongside 18+ as applicable. Selecting any child age band brings Families-policy requirements; no such compliance is established here.
3. **Child-directed audience:** select child age bands only if the product/content is genuinely designed for them and the owner completes the Families assessment. This app's source does not establish that.
4. **“All ages”:** do not select all age groups indiscriminately. The owner must confirm the complete experience/content is intended and appropriate for every selected band, including dynamically supplied articles/images, ads and external destinations.
5. If the app is not intended for children but may attract them, review store text, screenshots, icon, marketing and actual remote content to ensure those do not represent it as child-directed.

**Current target audience selection: REQUIRES OWNER CONFIRMATION. Do not change or declare it automatically.**

## If children are in the target audience

Before any Play submission, the owner should verify the current Families Policy and, at minimum:

- Ensure all content accessible to the selected child age groups is appropriate for those groups in every offered region, including remotely published articles and imagery.
- Ensure app functionality is not merely a website wrapper or primarily affiliate traffic; review external destinations and sharing links.
- Complete Target Audience and Content, Data Safety and IARC content-rating answers accurately and consistently.
- Disclose collection/processing by all SDKs and third parties, including admin-only authentication, advertising and other child data. FCM/customer notification code was removed from the current client; verify the final dependency graph.
- Apply all child and mixed-audience restrictions to advertising identifiers and other identifiers. The source release overlay removes Android advertising-ID/ad-services permissions, but the actual packaged manifest and SDK runtime have not been verified.
- For mixed audiences, determine and implement the required neutral age screen and age-appropriate ads treatment. No age screen was found in reviewed code.
- Use only ad SDKs and practices permitted for the chosen child age groups. Google Mobile Ads is present conditionally; SDK certification, configuration, ad content, personalization and child-directed treatment are not verified. UMP consent alone is not evidence of an age screen or Families compliance.
- Review support and privacy channels for child/guardian requests. Confirm whether Play account-deletion requirements apply to the retained admin-only accounts.

This is a policy-readiness checklist, not a legal determination.
