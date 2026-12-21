# Phase 6A settlement and provider QA

## Wallets and recovery

Offline gameplay starts with 500 local Vault Coins. A local Flash debit and its
engine checkpoint share the same atomic save. The tutorial grants the first
Level 3 Flash for free once per installation. Paid local uses cost 100, 150,
then 200 each. Only paid uses advance that curve. Each attempt starts a new
curve. Level 7 grants its 75 coins once per local campaign and its two moves
once per attempt. Each level can award the ordinary 10-coin replay bonus once.
A star upgrade awards the star difference and a three-star replay pays zero.

Verified paid coins and provider-funded reward coins are distinct server
balances. Neither is produced from an uploaded local score, save, wallet total
or device clock. The server wallet handles purchased booster inventory,
entitlement lookup, daily spin grants, manual pass claims and the configured
220-coin magnet exchange. The QA panel displays these balances separately.
General booster activation, the production Shop and the energy loop belong
to later phases. The starter pack and Vault Pass are exposed as verified
entitlements. The Gold Vault skin art is outside this checkpoint.

Firebase Admin validates player ID tokens. Firestore transactions write the
wallet and its operation, receipt or reward quota together. Clients have no
direct access to ledger documents. Purchase receipt keys bind the provider
transaction to its first verified Firebase UID. Duplicate deliveries and
orphan refunds are recorded. Refunds reverse the original grant. Consumed
paid items leave a signed deficit, which future credits repay. A refund can
remove ad suppression if the player has no other verified purchase. A paid
Vault Pass that naturally expires loses its max-key and skin benefits and
keeps forced ads suppressed. Daily pass grants require a manual UTC-day
claim with a maximum of 3,000 coins per verified billing period.

The server issues an expiring challenge before a rewarded ad. Only a verified
AdMob callback can settle it. The app stores the challenge and installation
ID before playback and checks the server after playback, restart or foreground
return. Continue and double-clear proofs apply only to their saved attempt.
A continue grants five moves and 15 seconds. Assist mode retains its untimed
clock. The double bonus applies only to first normal clears and excludes
Golden Relic rewards, boss rewards and replay awards. It credits local earned
coins. Verified booster, key and spin rewards stay on the server. Key ads
require zero keys and are capped at five claims per UTC day. Verification
pending, no fill, failed playback and dismissal alone grant nothing.

The QA view uses RevenueCat offerings and localized price strings. Purchase
and restore responses refresh the verified wallet. Restore requires the same
Firebase UID. The mFlip QA project uses the Sandbox override **Keep with
original App User ID**. The wallet independently rejects automatic receipt
transfers. Before allowing paid purchases, link a recoverable sign-in method
to the existing Firebase UID and verify same-account recovery on a second
device. Keep any cross-UID transfer in an operator-reviewed process with proof of account
ownership and an audit record.

Before production, reconcile RevenueCat purchase and subscription records with
the server receipt ledger through a trusted background job. Persist processing
progress and flag missing deliveries, unmatched purchases, refunds and
revocations for review. Apply corrections with the original provider transaction
ID through the same atomic settlement path. AdMob SSV is the authority for ad
rewards. Investigate missing callbacks using the saved challenge and provider
delivery evidence before making any correction.

## Run isolated QA

1. Start the Firebase Auth and Firestore emulators using
   `firebase emulators:start --project demo-mflip-phase5b --only auth,firestore`.
2. Set `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`,
   `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` and
   `GCLOUD_PROJECT=demo-mflip-phase5b`. Install with
   `npm --prefix server/wallet ci` and start with
   `npm --prefix server/wallet start`. The local server listens on port 8787.
3. Reverse TCP ports 8080, 9099 and 8787 over USB or use the Android emulator
   host gateway. Run Flutter in debug mode with
   `--dart-define-from-file=docs/mflip-monetization.local.json`. Copy the
   example file and keep the filled file local.
4. Open Feedback settings, then Monetization QA. Use the Google sample ad
   button for SDK playback. Google sample ad callbacks never credit a wallet.

Use an explicitly approved QA project and HTTPS ingress for genuine provider
callbacks. Set `MFLIP_ENABLE_ISOLATED_QA=true`,
`MFLIP_APPROVED_QA_PROJECT` to the QA project ID and `GCLOUD_PROJECT` to
the same value. Use the runtime service identity. Keep provider secrets in
the runtime secret store. The RevenueCat route accepts only signed SANDBOX
events from `MFLIP_RC_QA_APPS`, with `MFLIP_RC_AUTHORIZATION` and
`MFLIP_RC_SIGNING_SECRET`. Create the seven catalog IDs in Test Store and
attach them to an offering. Supply the Test Store public SDK key through
`MFLIP_RC_TEST_KEY`. HMAC and Authorization must both be enabled on the
QA webhook. See [RevenueCat Test Store](https://www.revenuecat.com/docs/test-and-launch/sandbox/test-store)
and [webhook verification](https://www.revenuecat.com/docs/integrations/webhooks).

For real AdMob SSV verification, provision an isolated QA rewarded unit with
the SSV endpoint and configure `MFLIP_QA_SSV_UNITS` on the server. Set
`MFLIP_AD_TEST_DEVICE` and the appropriate platform QA rewarded unit in the
app. Register that same device as a test device and verify the test-ad label
before viewing any custom unit. Use `-PmflipQaAdMobAppId` on Android or a
local QA plist setting on iOS for an isolated app ID. Default manifests use
Google's sample app IDs. Interstitials always use Google sample unit IDs and
are checked at natural transitions after Level 5 with a 180-second cooldown.
See [Google test ads](https://developers.google.com/admob/flutter/test-ads)
and [rewarded SSV](https://developers.google.com/admob/flutter/ssv).

UMP controls ad readiness and exposes Privacy Settings when applicable. The
iOS ATT request runs after the first Level 1 clear, with neutral copy. The
iOS plist includes Google's published SKAdNetwork identifiers. Validate iOS
on hardware, configure QA consent messages, and complete store privacy and
publisher declarations before release. See [Google UMP](https://developers.google.com/admob/flutter/privacy)
and [iOS privacy setup](https://developers.google.com/admob/ios/privacy/strategies).

### Physical Android provider verification

- AdMob used the dedicated unlisted **mFlip QA Android** app, its **mFlip QA
  Rewarded SSV** unit, app-level Test mode and the registered Samsung test
  device. The Google sample ad displayed the test label without awarding a
  server reward. The QA unit sent a signed callback that bound the correct
  Firebase player and challenge, credited one Flash Peek, and acknowledged two
  repeat deliveries without changing the wallet revision. The signed AdMob
  console probe checks ingress and signature validation without settling a reward.
- UMP allowed requests after the Samsung moved to validated Wi-Fi. The QA
  panel exposes the SDK diagnostic and retry action. To verify the regional
  flow, publish an applicable consent message for the QA app and use
  `MFLIP_UMP_TEST_DEVICE` and `MFLIP_UMP_DEBUG_GEOGRAPHY` with the SDK's
  registered test device. This run did not display a regional consent form.
- The dedicated **mFlip** RevenueCat project sent signed Sandbox webhooks from
  its Test Store for `mflip_coins_small`, `mflip_remove_ads`, and
  `mflip_vault_pass_monthly`. The QA ledger accepted all three for the same
  player, and the device showed 500 paid coins and active Vault Pass benefits.
  Cancelling the purchase dialog granted nothing. Same-identity restore
  left the verified balance unchanged. Two replays of a genuine renewal with
  its original RevenueCat signature were acknowledged as duplicates with an
  unchanged wallet revision. Two locally signed replays using the actual coin
  event and transaction IDs also left the wallet and receipt unchanged. The
  existing Test Store monthly price is a US$0.99 sandbox placeholder.
- The callback-only HTTPS tunnel forwarded `GET /providers/admob` and
  `POST /providers/revenuecat` to the isolated QA server. The Firebase Auth,
  Firestore and wallet client endpoints stayed private. Quick Tunnel hostnames
  expire when the tunnel stops. Update both dashboards to a stable, approved
  mFlip-only HTTPS endpoint before repeat provider testing.
- Test Store runs without a Google Play Billing or Apple store transaction.
  Verify native platform billing, cross-device account recovery and any
  supported refund and revocation scenarios in their respective QA environments.

## Shop integration

The Shop uses the current RevenueCat offering and its localized price strings.
Only Test Store keys are accepted. Missing packages remain visible with checkout
disabled. Campaign coins, paid coins and reward coins have separate balances.

The original wallet summary could not distinguish the Starter Bundle from
other purchases that suppress ads, or identify which checkout changed a balance.
The authenticated wallet read now includes permanent ownership, Pass history,
today's UTC claim and the current period total. The read-only
`POST /purchase-status` looks up the signed Test Store receipt for the
authenticated player, exact product and transaction. A mismatched request
returns the same pending status as a missing receipt. These reads grant nothing.

The Shop persists a pending receipt reference per player and retries on refresh
or reopen. A deferred payment without a transaction ID stays unconfirmed.
Restore refreshes the same account's server wallet. Verify native store-specific
transaction identifiers and deferred-payment recovery before enabling any
additional store.

## Production release gates

- Replace the temporary QA tunnel with an approved stable mFlip-only HTTPS
  endpoint. Keep QA isolated, and use a restricted runtime identity and managed
  secrets for any separately approved production settlement deployment.
- Validate all seven catalog products and their Blueprint benefits and prices,
  including the US$4.99 monthly Vault Pass. The starter pack, medium and large
  coin packs, and booster kit still need provider QA.
- Verify Google Play and Apple billing in their native QA environments,
  including purchase, pending, cancellation, restore, subscription lifecycle,
  and supported refund and revocation events. Verify iOS ads and the post-Level
  1 ATT prompt on physical hardware. Publish and verify the applicable UMP
  messages and Privacy Settings flow, and complete store and publisher privacy
  declarations.
- Verify recoverable sign-in and same-account purchase recovery on a second
  device. Implement and verify provider reconciliation and the operator-reviewed
  account-transfer procedure described above.
- Obtain separate approval before enabling production monetization, live ads or
  billing. The Phase 6A client disables monetization in release builds, and the
  wallet accepts only isolated QA configuration and sandbox provider events.
