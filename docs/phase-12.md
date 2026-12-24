# Phase 12 backend and sponsor handoff

## Status

The baseline was clean `main` at `2036cd18136c7ea4507c3ff03eb10b48769b6b84`.
The local and remote annotated `phase-11b-integrated-qa` tag peeled to that
commit. The accepted baseline was 175 Flutter tests and 36 server tests.

The implementation is available for isolated review. Browser QA used local
Firebase emulators and a simulated payment verification result. Samsung QA
used a separate debug app and injected fixtures. No deployment, billing plan
change, production prize distribution or external payment took place.

## Repository contracts

The existing `PlayerAuth`, `CampaignCloudRepository`, wallet and referral
contracts still own those responsibilities. `lib/data/repositories/contracts.dart`
adds shared profile, leaderboards, contests and sponsorship contracts.
`http_services.dart` supplies an injected transport and token source through
`package:http`, with HTTPS or explicit loopback for emulator testing.
`memory.dart` supplies provider-independent in-memory implementations.
The existing wallet presentation gateway re-exports the shared competition
contract for callers.

Gameplay and repository contracts have no Firebase imports. The expanded directive check covers game and feature packages and the
repository contracts. The account preferences screen now relies on the
account lifecycle adapter for failure codes. QA sponsor initialization in
the composition root requires a non-release build, MFLIP_SPONSOR_QA=true
and a loopback MFLIP_QA_WALLET_URL. The authenticated client checks the
saved UID against the current Firebase user before requesting a token.
The existing verified retention status still provides profile awards. The
local humorous title setting is also sent to the QA preference endpoint when
configured. Its local display preference survives offline writes. Cross-device
preference retry after offline changes needs further verification.

The accepted native and PC
campaign HTTP path, sparse journal, old-client write barrier, Web challenge and
referral aliases are unchanged.

A future Laravel or Node.js provider would implement the same repository
contracts and token bridge. It must preserve verified UID mapping, response
shapes, trusted settlement identifiers, campaign revision checks and account
deletion semantics. This phase did not migrate existing data.

## Competition

The Daily Vault server replay validates the ticket, mode, rules, play time and
deterministic taps before a score can enter a leaderboard or contest. A contest
entry requires a qualifying server evidence record issued after the player
joined. Campaign, assisted and practice results cannot use that Daily Vault
proof path. A legal replay and plausibility checks cannot establish a human
played the run or eliminate automation.

Weekly, monthly and all-time records use the existing Admin SDK and wallet
transaction store. Ranked submissions update per-player ranking records
rather than rewriting a shared global list. Reads are bounded to the top 50,
with score, time and stable internal identity as tie-breakers. Existing
30-player weekly cohorts, Friends availability and limited legacy snapshots
are preserved. Title awards and contest grants are idempotent. Title windows
are enforced at read time, separately from cleanup. The weekly window is
seven days and the monthly window is 30 days. Humorous title opt-out is
supported by the authenticated profile endpoint. Public visibility retains
the accepted privacy restriction.

The rollup supports the existing five title IDs and styles. Weekly best score,
single-run combo and humorous mismatch evidence and the monthly best score
can be derived from verified Daily Vault data. The humorous title uses the
highest verified mismatch count among the bounded global candidates with
opt-out applied. It remains private by default. Weekly #1 uses the global
weekly standings. Monthly #1 uses monthly standings. Ties use the indexed
ordering with document ID as the final stable key. Administrator-only jobs
close the most recently completed week or month. Schedule them at Monday
00:00 UTC and the first of the month 00:00 UTC when deployment is approved.
No hosted scheduler has been activated.

### Ranked boss verification

For isolated QA, compile server/wallet/boss_replay.dart with the Dart SDK
from a working directory outside the Flutter package using absolute
paths. Supply the project's package map explicitly. For example, from
a temporary directory after running flutter pub get in the project:

```powershell
$repo = 'C:\xampp\htdocs\Project\mflip'
dart compile exe --packages="$repo/.dart_tool/package_config.json" "$repo/server/wallet/boss_replay.dart" -o verifier.exe
```

Set MFLIP_QA_BOSS_VERIFIER to
that executable on the local server and in the Node test environment.
A newly scheduled tournament then uses the canonical rules-v2 Runic
Sentinel board. The default unconfigured test variant uses verified Daily
Vault evidence. Each contest retains its original rules. The QA weekend
boss format is one ranked Sentinel encounter per attempt. A multi-boss
sequence and a production event calendar have no acceptance evidence.

POST /contests/boss-start requires an open, paid, approved competition
and an authenticated entrant. POST /contests/boss-finish accepts the
contest ID, ticket and bounded tap sequence. The server derives duration
from the ticket, so network transit time counts. The verifier replays
each accepted tap, legal flip, mismatch, telegraph and swap against the
existing Dart FSM. It rejects incomplete and implausibly fast runs and
derives the score, stars, combo, misses and qualifying boss time. It
never consumes campaign saves, boosts, Heat or wallet inventory. The
single-use receipt and best result are committed transactionally. Only
verified boss times qualify for mSpeed Demon. Replaying deterministic
inputs is insufficient protection against automated play.

Only the separate local MFLIP_ENABLE_CONTEST_PRIZE_QA flag allows a
synthetic 150-coin promotional award to each of up to three winners.
Suspension, refund review, deletion and the kill switch constrain grants.
The QA amount is not an approved production prize schedule.

## Sponsor orders and payment

| Placement | Server price | Reservation |
| --- | ---: | --- |
| Branded Mystery Box | NGN 5,000 | Seven UTC days |
| Sponsored Vault Theme | NGN 10,000 | Seven UTC days |
| Sponsored Weekend Tournament | NGN 15,000 | A Saturday and Sunday in UTC |

The server computes price and dates. A transaction checks each occupied
calendar day and reserves bounded inventory for 30 minutes. The order's
reference, amount and currency are fixed before checkout. Unpaid holds can
expire or be replaced. Late or conflicting verified payments are recorded
for refund review. PNG creatives are size- and dimension-limited, validated
and stored without active content. The service never retrieves remote
creatives or advertiser destinations. A moderator must review the actual
image, business, message and destination for the family-safe content policy.

The Flutterwave Standard v3 adapter uses a test secret and verifies the v3
`verif-hash` header with a constant-time comparison. It independently fetches
the payment from the provider and matches successful status, transaction
identifier, order reference, currency and exact amount. The transaction
receipt is single-use. A redirect never grants anything. A successful
verified order moves to `pending_review` and authorized approval is separate.
Rejection, cancellation, suspension, expiry and refund-required states are
tracked. An additional successful charge on the same order has its own
refund receipt and leaves the original placement eligibility intact.
Refund recording is an operator reconciliation action after provider
confirmation. Automatic refunds and provider refund-event
verification remain unverified.
[Flutterwave v3 Webhooks](https://developer.flutterwave.com/docs/webhooks) ·
[Flutterwave Standard](https://developer.flutterwave.com/docs/collections-inflow/flutterwave-standard) ·
[Transaction verification](https://developer.flutterwave.com/docs/transaction-verification)

The backend uses a verified Firebase token, checks the deletion tombstone
and enforces the `sponsorAdmin` custom claim for moderator actions. Order
status is available to the submitting advertiser. Only eligible, paid,
approved orders can appear in the public placement snapshot. Public
responses omit advertiser contact details, identifiers and payment data.
Firestore rejects client writes to orders, inventory, creatives, contests,
leaderboards, titles and wallet records. Direct legacy campaign access is
limited to the owner and retains the migration write barrier. Deletion
removes competition entries, creative, identifying order details and
personal preferences. It retains necessary financial state for refunds and
abuse prevention.

## QA endpoints and handoff

Run the existing Node backend against a disposable local Firebase emulator
project. The feature requires the backend's local-mode check and
`MFLIP_ENABLE_SPONSOR_QA=true`. Keep the Firestore sponsor kill switch off
until a synthetic approval and disclosure are ready to exercise. Use
synthetic advertiser and moderator accounts. Checkout additionally needs
the server-side settings `MFLIP_FLW_TEST_SECRET`, `MFLIP_FLW_WEBHOOK_HASH`
and `MFLIP_FLW_QA_RETURN` with an authorized HTTPS callback. No approved
sandbox credentials were available. No genuine checkout, webhook, refund
or public deployment was attempted.

- Public contracts, while QA-enabled where required: `GET /sponsors/catalog`,
  `/sponsors/placements`, `/sponsors/creative` and `/contests`.
- Authenticated advertiser operations: `POST /sponsors/reserve`, `/status`,
  `/checkout` and `/reconcile` under the same prefix.
- Moderator operations: `POST /sponsors/admin-list`, `/admin-asset`,
  `/moderate` and `/switch`; contest `/schedule`, `/close`, `/settle`,
  `/rollup` and `/cleanup`.
- Player contracts: `POST /profile`, `/titles/preference`,
  `/contests/join`, `/contests/submit`, `/contests/scores`,
  `/sponsors/metric` and `/sponsors/report`. Aggregate reports are limited
  to the order owner or an administrator.
- Sandbox webhook: `POST /providers/flutterwave`.

The responsive sponsor portal at /sponsor-portal/ uses pre-provisioned
synthetic .invalid accounts in the loopback Auth emulator on port 9099.
The server restricts the session bridge to this emulator. Session tokens
stay in memory. Administrative rights come from the verified token. The
moderator can inspect submission details, review an image, approve, reject,
suspend, view audit entries, schedule a tournament and inspect aggregates.
Use the approved production identity provider and separately reviewed
moderation roles before opening the service to advertisers. The intended
hostname is sponsors.mflipgame.com. No DNS or hosting changes were made in Phase 12.

The Mystery Box emblem and disclosure are limited to eligible campaign
runs. Each closed vault uses the same art independent of relic identity.
The Saga Map has a separate themed banner above chapter navigation where
height permits. Daily Vault's Challenge tab opens the branded tournament.
Only the map and lobby expose destination actions. Tournament entries
recheck eligibility and show verified rankings.

Cache art for six hours where appropriate. The client only displays
it while a short placement lease is current. It renews placement metadata
every 60 seconds and expires unconfirmed data after two minutes. The backend
cache is ten seconds. Expiry is enforced separately and missing, disabled,
invalid or stale placements use the existing game art. Offline clients cannot
receive immediate revocation. The lease caps how long a recent approval can
survive loss of connectivity. Production policy and timing still need
runtime acceptance. In-game placements never click through. Aggregate
analytics use consent, active placement checks and daily player/placement
deduplication without exposing player identities to advertisers.

## Scaling

The [scaling runbook](BLAZE_SCALING_RUNBOOK.md) models three MAU bands in
Iowa. It covers balanced Firestore usage, the retained campaign history,
referral and leaderboard calls, sponsor assets, rollups, storage and egress.
The estimated gross totals under the specified assumptions are $3.94,
$39.40 and $393.96 per month. They are projections. Billing changes,
managed indexes, load tests, production hosting and scheduled functions need
their own authorization.

## Verification

| Check | Result |
| --- | --- |
| Full Flutter regression | PASS. 182 tests on the final Phase 12 working tree, including the ranked HUD lifecycle regression. |
| Full server regression | PASS. 39 tests carried forward from the accepted backend verification, including Firestore emulator transaction races, payment replay, duplicate charge refund recording and contest grant replay. |
| Authenticated Firestore ACL | PASS. Seven direct emulator assertions cover owner access, cross-account denial, protected writes and tombstone revocation. |
| Local HTTP smoke | PASS. Portal route and catalog load. Missing auth and unauthorized moderation are rejected. Unconfigured checkout is unavailable. Public placements remain empty with the kill switch off. |
| Static analysis and Dart formatting | PASS. |
| Engine and SDK boundary, dependency lockfile, Git whitespace and credential checks | PASS. The lockfile change promotes the already locked HTTP dependency to direct without a version change. |
| Actual Flutterwave sandbox payment and refund | BLOCKED. No authorized credentials or webhook endpoint available in this workspace. |
| Sponsor UI runtime | PASS for all three synthetic placements on Samsung and Chrome advertiser and moderator flows. The ranked Sentinel trial also passed connected QA after the board lifecycle fix below. |

Reproduce the automated checks with `flutter pub get --enforce-lockfile`,
`dart run tool/check_engine_boundary.dart`, `flutter analyze --no-pub` and
`flutter test --no-pub`. Run `npm test` from `server/wallet` with
`FIRESTORE_EMULATOR_HOST=127.0.0.1:8917` and
`MFLIP_REFERRAL_EMULATOR=1` for the full server suite.

The existing Phase 11B device performance, audio, provider, compliance and
production gates remain in [Phase 11B](phase-11b.md). Additional Phase 12
gates include genuine Flutterwave sandbox payment, webhook and refund
verification, actual sponsor delivery, moderation operations, competition
eligibility and production rollout review. Public leaderboards remain
disabled pending validation of privacy-safe public player identities.
Keep raw Firebase UIDs and private account details out of public standings.

## Runtime evidence

QA captures are local in %TEMP%/mflip12 and excluded from Git. Chrome
captured portal.png, phone.png, reservation.png and moderation.png.
The simulated charge used the server settlement interface, then a separate
moderator previewed and approved the submission. The test verified the
scheduled state. The Samsung captured map.png, vault.png, picked.png,
boss.png, daily.png and cup.png. The first pick revealed a relic, and
the boss board retained its original lids. The fixture used the existing
Flutter screens with a synthetic Jade House campaign. These captures
do not establish real advertiser delivery or provider attribution.

### Connected Vault Cup follow-up

The revised Cup reuses the HUD portrait and identifies one ranked guardian.
The first connected start exposed a blank board when insertion of the HUD
disposed the Flame host. A stable key now preserves the mounted board.
The focused host regression, canonical replay and sponsor delivery tests
passed. The complete Flutter suite was then rerun with the lifecycle fix.

On a Samsung SM-A127F the QA app joined Jade House Vault Cup
`2772b670-5397-490a-b206-ba06cf302d9c` against local Auth and Firestore
emulators. ADB taps on the physical screen selected slots 0, 2, 1, 6, 3,
5, 4, 7 in the Level 10 rules-v2 trial. The compiled server verifier and
a separate replay of the same sequence agreed on 2,810 points, three stars,
four consecutive matches and zero misses in 23,099 ms excluding the four-second
peek. The previously unscored entry became the sole ranked entry with a used
ticket. The device showed the same score at rank 1. Prize settlement was
disabled and no grants were written. Existing automated negative and race
tests cover invalid modes, resubmission and duplicate settlement.

Local evidence includes fixed-joined.png, sentinel-peek.png, ranked-boss.png,
ranked-swap.png, ranked-verified.png and ranked-standings.png. These supersede
cup.png for tournament review.

## Affected files

| Area | Files |
| --- | --- |
| Repository contracts | `lib/data/models/seasonal_titles.dart`, `lib/data/repositories/contracts.dart`, `lib/data/repositories/http_services.dart`, `lib/data/repositories/memory.dart`, `lib/features/profile/seasonal_titles.dart`, `lib/services/monetization/wallet_client.dart` |
| Backend | `server/wallet/boss_replay.dart`, `server/wallet/account.mjs`, `server/wallet/competition.mjs`, `server/wallet/events.mjs`, `server/wallet/http.mjs`, `server/wallet/sponsors.mjs`, `server/wallet/sponsor_portal.mjs`, `server/wallet/store.mjs` |
| Config and checks | `firebase.json`, `firestore.indexes.json`, `firestore.rules`, `pubspec.yaml`, `pubspec.lock`, `tool/check_engine_boundary.dart` |
| Tests | `test/widgets/sponsor_delivery_test.dart`, `server/wallet/test/sponsors.test.mjs`, `test/services/repository_contracts_test.dart` |
| Sponsor surfaces | `lib/features/sponsors/boss_trial.dart`, `lib/features/sponsors/sponsor_banner.dart`, `lib/features/sponsors/sponsor_experience.dart`, `sponsor-portal/index.html`, `sponsor-portal/portal.css`, `sponsor-portal/portal.js` |
| Composition and account | `lib/app.dart`, `lib/main.dart`, `lib/data/cloud/firebase_sync.dart`, `lib/services/account_lifecycle.dart`, `lib/features/settings/account_preferences.dart` |
| Game and navigation | `lib/game/components/boss_hud.dart`, `lib/game/components/vault_box_component.dart`, `lib/game/mflip_game.dart`, `lib/features/gameplay/gameplay_screen.dart`, `lib/features/retention/daily_vault_screen.dart`, `lib/features/saga_map/saga_map_screen.dart` |
| Documentation | `docs/BLAZE_SCALING_RUNBOOK.md`, `docs/phase-12.md` |
