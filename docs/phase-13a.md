# Phase 13A — Home, branding and mFlip Ad-Free

## Scope

Reviewed main at d7f837eeef5f466dcf634a03900fbd2c7169f47d, annotated phase-13-social-share-card, matching origin and successful [checkpoint workflow](https://github.com/9jaDevo/mflip/actions/runs/51251623112). Baseline 186 Flutter and 39 server tests. Proposed checkpoint `phase-13a-ux-branding-monetization`. No deployment or store changes.

## Brand and navigation

The original gold chest, faceted turquoise lock and deep violet sun disc use one silhouette. The opaque master is assets/images/mflip.png. The foreground is assets/images/vault.png. Android uses density-specific launchers, a separate adaptive foreground and a single-color Android 13 layer. iOS uses the existing AppIcon slots and LaunchImage catalog. The challenge host permits only the named new web icons and manifest alongside the previous asset list. The manifest intentionally inherits the current challenge URL so an installation does not replace a personalized deep link with a generic launch route.

VaultHome reuses the chapter room painter, live SessionProgress, local spendable Vault Coins and VaultStatus. Home, Saga Map, Events and Profile share VaultNavigation, using a rail on wide displays. Events reuses Daily Vault with login, spin, challenge and leagues. The existing eligible tournament banner remains in Challenge. No fabricated tournament is shown offline. Home links directly to the store and invitation screen. Map and Profile retain their shortcuts.

The first launch still starts the tutorial. The tutorial victory offers Continue to Home. Repeat wins retain Next Level and Home. Returning saves land on Home. Continue Playing goes straight to the unlocked encounter with existing Assist preferences. The sliders control opens Run options for practice and equipment. Android Back and desktop Escape pause an active game. Home keeps Flame mounted, excludes gameplay focus, suspends sound and gameplay and requests the normal checkpoint. A restored checkpoint waits for Resume Game. While an encounter is suspended a different map or daily start is declined until the original run is finished or explicitly abandoned. No new key or attempt is charged on resume. Existing deletion, profile, campaign, challenge and referral architectures are unchanged.

## Annual access

Only `mflip_ad_free_annual` is offered in place of lifetime removal. The prior `mflip_remove_ads` remains a server product and an old pending receipt can still be checked. Historical Starter, Pass and other existing payer protections continue. Mandatory third-party ads are suppressed by either permanent protection or the current verified paid annual period. Optional rewarded ads and ambient sponsorships are independent. There are no other annual benefits.

The server-only signed sandbox webhook and existing wallet transaction retain the latest annual period independently of permanent payer count. The receipt and delivery records protect against replay. A normal cancellation preserves access until the period ends. A verified refund or revocation withdraws access, an explicit refund reversal can restore it, and a delayed event for a prior period cannot replace a newer one. The server clock checks expiry without relying on a scheduled webhook. Restore refreshes the authenticated wallet. No checkout callback or client clock grants access. A missing wallet or a timed-out entitlement check skips forced advertising. Store availability, pending verification, cancellation and failure use existing Shop handling. The customer context follows the authenticated UID and the wallet cache resets when its owner changes. Keep RevenueCat transfers disabled pending reconciliation.

**Price proposal only** — US$1.99 per year for owner review. This sits below the retired US$2.99 lifetime SKU and the US$4.99 monthly Pass. No price constant or store offering was created.

### Revised Starter Vault Bundle

The one-time `mflip_starter_pack_v2` retains 1,000 Vault Coins, three Flash Peeks, two Relic Magnets and one hour of Unlimited Keys. Its price comes from localized store metadata. The revised SKU does not increment the permanent forced-ad suppression counter. The ledger still verifies and settles it once per account, with existing refund handling. It has its own purchase ownership record, so owning the legacy bundle does not invalidate a legitimate revised receipt.

Retire `mflip_starter_pack` from storefront sale before release and provision the revised SKU separately. Keep the old product mapped for purchase restoration and verified lifecycle events. Set `MFLIP_LEGACY_STARTER_RETIRED_AT` to the actual retirement instant as an ISO 8601 UTC timestamp on the webhook backend. An unknown legacy receipt is accepted only if its provider-verified purchase timestamp predates that instant. With the setting absent or invalid, unknown legacy receipts are refused and existing receipts retain refund and restoration support. Before rollout, confirm the retirement date and reconcile any eligible historical receipts absent from the ledger. Previously saved pending Starter checkouts without a product ID continue to verify against the old SKU. New pending checkouts persist the exact purchased SKU.

Reviewed [RevenueCat webhook lifecycle](https://www.revenuecat.com/docs/integrations/webhooks/event-types-and-fields), [Test Store limitations](https://www.revenuecat.com/docs/test-and-launch/sandbox/test-store), [Play subscription lifecycle](https://developer.android.com/google/play/billing/lifecycle/subscriptions) and [Apple auto-renewable subscriptions](https://developer.apple.com/app-store/subscriptions/). Before release configure a one-year auto-renewing product, Google base plan, Apple subscription group and corresponding RevenueCat package. Validate exact store IDs, period and localized price mapping, grace periods, payment retry, refund, restore, management links, renewal disclosures, privacy and terms in each sandbox. The receipt lookup currently targets Test Store only. Isolated contract tests do not establish provider delivery or store approval.

## Release gates

All previous gates remain, including physical sustained performance and audio, HPE frame stalls, signing, iOS builds, Apple authentication, Play Games features, privacy and deletion hosting, telemetry and symbol verification, advertising consent and provider validation, billing, campaign sync rollout, attribution and referral verification, sponsor payments including Flutterwave sandbox, identity privacy for public rankings, public challenge hosting, and economy review. Phase 13A visual acceptance applies to the checkpoint. Production remains disabled.

## Runtime evidence

Local review folder `Documents/mFlip-Phase-13A-review` outside Git. Separate Android debug package `com.mflip.game.qa13a`, no provider secrets or production purchases. No published assets.

| File | Observation |
| --- | --- |
| mflip.png, drawer.png | Standalone 1024px artwork and Samsung One UI launcher. QA13A appears alongside older development installs. |
| fresh.png, completion.png | SM-A127F 720×1600, direct tutorial and three-star clear with Continue to Home. |
| mobile-home.png | Returning user after update, Level 2, 600 coins, five keys and Heat tier 1. |
| desktop-home.png | Official HPE developer emulator, 1728×1080. Separate save. A timeout and retry left four keys and no Heat. |
| map.png, events.png, profile.png | Samsung primary tabs. Daily Vault in offline practice state. |
| starter-revised.png | Samsung final QA build. The Starter card lists coins, boosters and one hour of Unlimited Keys. The offer is unavailable in this unprovisioned build. |
| shop.png, annual.png, invite.png | Earlier Store capture, annual terms and unconfigured invitation service. The final Starter card is shown in starter-revised.png. |
| active.png, pause.png, preserved.png, restore.png, resumed.png | Started Level 2, Android Back, Home, force-stop, cold launch and resume. The saved attempt remained available with 5/5 keys, 11 moves and 600 coins. No claim of frame-exact timer measurement. |

## Checks

- The initial complete Flutter run exposed two navigation tests interacting with covered preparation controls. Both tests now open Run options through Home. All nine focused Home, navigation and desktop tests passed, retaining the practice, inventory and keyboard assertions.
- Final complete Flutter run passed 190/190 in 3m26s. The combined total was 230/230. Git whitespace, changed-file credential scan and the original 60-file manifest comparison passed.
- All 40 Node tests passed, including Firestore emulator tests, challenge/referral compatibility and signed webhook contract cases. No real financial transaction. The new ledger case covers activation, cancellation through expiry, renewal, late events, duplicate delivery, refund, reversal, ownership isolation and prior lifetime protection.
- Locked offline dependency resolution, static analysis, formatter and engine/SDK boundary checks passed. Separate ARM64 and x86_64 debug builds installed. No physical iOS or store sandbox evidence. No external attribution retest, gameplay tuning or performance soak.

- Starter correction verification passed 14 Flutter Shop and monetization tests and 18 server ledger tests. These checks cover revised SKU routing, legacy pending receipt recovery, retained benefits, refund, duplicate settlement and the retirement cutoff.

## Affected files (61)
- `android/app/src/main/res/drawable/vault_mark.xml`
- `android/app/src/main/res/drawable/vault_silhouette.xml`
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
- `android/app/src/main/res/mipmap-anydpi-v33/ic_launcher.xml`
- `android/app/src/main/res/mipmap-hdpi/ic_launcher.png`
- `android/app/src/main/res/mipmap-hdpi/vault_foreground.png`
- `android/app/src/main/res/mipmap-mdpi/ic_launcher.png`
- `android/app/src/main/res/mipmap-mdpi/vault_foreground.png`
- `android/app/src/main/res/mipmap-xhdpi/ic_launcher.png`
- `android/app/src/main/res/mipmap-xhdpi/vault_foreground.png`
- `android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png`
- `android/app/src/main/res/mipmap-xxhdpi/vault_foreground.png`
- `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png`
- `android/app/src/main/res/mipmap-xxxhdpi/vault_foreground.png`
- `android/app/src/main/res/values/vault.xml`
- `assets/images/mflip.png`
- `assets/images/vault.png`
- `docs/phase-13a.md`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png`
- `ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png`
- `ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@2x.png`
- `ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png`
- `ios/Runner/Base.lproj/LaunchScreen.storyboard`
- `lib/features/gameplay/gameplay_screen.dart`
- `lib/features/home/home_screen.dart`
- `lib/features/retention/daily_vault_screen.dart`
- `lib/features/retention/vault_status.dart`
- `lib/features/shop/shop_art.dart`
- `lib/features/shop/shop_screen.dart`
- `lib/services/monetization/contracts.dart`
- `lib/services/monetization/monetization_session.dart`
- `lib/services/monetization/revenuecat_catalog.dart`
- `lib/services/monetization/wallet_client.dart`
- `server/wallet/challenge_host.mjs`
- `server/wallet/http.mjs`
- `server/wallet/ledger.mjs`
- `server/wallet/providers.mjs`
- `server/wallet/test/ledger.test.mjs`
- `test/services/shop_test.dart`
- `test/widgets/endless_navigation_test.dart`
- `test/widgets/home_test.dart`
- `test/widgets/pc_desktop_test.dart`
- `web/favicon.png`
- `web/icons/mflip-192.png`
- `web/icons/mflip-512.png`
- `web/index.html`
- `web/manifest.json`
