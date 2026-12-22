# Privacy declaration working inventory

Review declarations against network captures and the archive supplied to each store. SDK presence alone does not establish a data flow. Current monetization runs only in opted-in QA builds. Production Analytics and Crashlytics collection are disabled.

| Code or SDK | Data and purpose to review | Current behavior and release evidence |
| --- | --- | --- |
| Firebase Auth and Play Games Services v2 | Account ID, authentication material and optional platform-linked identity for support, sync and recovery | Cloud needs build configuration. Android platform Game Services are configured separately. No email needed for our progression records. Review Google provider handling. |
| Sign in with Apple and Firebase Auth | Apple provider subject and credentials for linking or reauthentication | iOS opt-in build flag. Requests no name or email scope. Relay emails, if supplied by the provider, are not used for account matching. Native QA pending. |
| Firestore / HTTPS campaign sync | UID-bound campaign levels, ranked runs, unlocked achievements and milestone receipts | PC uses HTTPS campaign sync and native uses Firestore. Local-only play remains available. |
| Trusted wallet and RevenueCat | Player UID, purchase identifiers, products, balances and entitlement history for fulfillment, restoration and fraud prevention | QA only. Provider receipt data and ledger entries require retention and refund review. |
| AdMob, UMP and ATT | Ad interactions, diagnostics, ad identifiers when applicable, consent state | AdMob measurement delay configured. Review Google SDK disclosure, server reward data and platform privacy behavior for enabled production. No ATT prompt during Level 1. |
| Analytics and Crashlytics | Typed interactions, diagnostics and SDK installation identifiers | Isolated QA only with explicit opt-in. No raw account, referral or payment identifiers in custom event payloads. Real SDK collection and deletion/retention need verification. |
| Local save, preferences, notifications, artwork and audio | Local progress, settings and reminders | Path provider, shared preferences, Flutter, Flame, Rive and audio have local game uses. Audit SDK manifests for privacy declarations on macOS. Notifications are eligibility- and consent-gated. |
| Phase 10 challenge and ads | Public challenge display name, short-lived link token and score on hosted challenge. No tracking in local playables. | Production hosting remains pending. Google and TikTok adapters have their documented SDK references. No install attribution or referral grant service enabled. |

Likely store categories if relevant services are enabled include identifiers, purchases/financial history, gameplay and product interaction, diagnostics, and device identifiers. Some SDK data may be linked to an account or used for advertising, depending on provider and configuration. Review collection, sharing/service-provider exemptions, tracking, encryption, deletion, and whether collection is optional for each submitted platform. Do not copy these draft labels verbatim to the consoles.

[Google Data Safety](https://support.google.com/googleplay/android-developer/answer/10787469) · [Google Mobile Ads disclosures](https://developers.google.com/admob/android/privacy/play-data-disclosure) · [Apple App Privacy details](https://developer.apple.com/app-store/app-privacy-details/) · [Apple privacy manifests](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)
