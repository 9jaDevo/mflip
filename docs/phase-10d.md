# Phase 10D · Generated campaign and local practice

Isolated implementation against main at `37c4c4daaea381726fb4ea2f28e10f0e7aac9228` (phase-10c-referral-module). Blueprint v3.1 §§2.4–2.5 and the approved decisions A–J apply. No production migration or service activation is part of this change.

## Rules and progression

- Keep the original levels_1_to_20.json as immutable v1 data for saved games and shared challenges. New campaign attempts use LevelGenerator v2 and a canonical seed. The Node mirror and Dart generator share 22 serialized test vectors, including 1, 5, 10, 20, 21, 50, 75, 100, 150, 250, 500, 1,000, 10,000 and the final supported ID. A rules change needs a new version. Preserve the configuration, seed and time limit of existing challenges.
- IDs span 1–2,147,483,647. The technical ceiling suppresses overflow into the next ID. It does not award a campaign completion. The last chapter contains seven playable levels. At most 6,442,450,941 lifetime stars fit comfortably in exact integer JSON range. No ID-sized list is allocated. Generation caches at most 32 canonical configurations, tries at most eight modifier layouts and falls back to the same valid dimensions and allowances without optional modifiers.
- The tutorial retains six vaults and seed 41. The first three levels allow a five-second peek, then four seconds through Level 10. Active positions alone form rows, adjacency, hit tests and pair counts. The approved bands cover all even counts from 6 through 24. Each decade includes a mini-boss at 5 and a guardian at 10. The four original bosses repeat in sequence. Guardian HP equals available pairs in v2. Level 5 uses a three-move cooldown. Post-boss recovery favors smaller simple boards.
- Campaign, Daily Vault, challenge and practice use explicit modes. Only unversioned historic snapshots use the Level 100 daily sentinel. Campaign 100 and Daily Vault have separate seeds, participation and settlement. Personalization never changes competitive or shared boards.
- The Saga Map pages ten levels at a time, with chapter stars, completed levels, lifetime stars and a shortcut back to the current chapter. Later chapters reuse the Sunlit and Cobalt art. The profile uses lifetime totals. High scores compare only like rules and ranked results.
- Players can decline the automatic Heat pair before play without forfeiting their tier. Three stars still require 35% remaining moves and three consecutive matches except on a v2 three-pair board with one automatic Heat pair. There both remaining manual pairs must match consecutively. This exception does not change combo evidence. The 28 original IDs and 1,090 Gamerscore stay unchanged. mFlip Champion requires three qualified stars on each of the first 20 levels. mGolden Touch counts any three qualified levels. Full boards and genuine matches remain necessary for the relevant skill badges. Existing unlocks survive migration.

## Assistance and fairness

The device stores 20 completed campaign outcomes, including accuracy, moves, time, duration, boosters and assistance. The integer rating starts at 500 on a 0–1000 scale. A win weights accuracy twice and remaining move and time fractions once, subtracting 40 per booster. Assisted samples cap at 500. A finalized loss contributes zero. Each update uses three parts previous rating and one part new sample. Below 320 or above 680 changes the practice bias by one tier from neutral, with a three-attempt cooldown. Only pre-run adaptive practice uses this bias. It runs offline with no model, remote inference or external AI dependency.

Final losses on the same level offer normal retry, a tip, +1.5 seconds of peek, +20% moves rounded up and the full Assist suggestion, in that order. Assistance is optional and free. A suspended or abandoned attempt does not count as a completed failure for the estimator. Assisted progress may advance the campaign and earn ordinary stars, while ranked records and skill evidence remain separate. Practice bypasses energy, inventory, economic settlement, progression, achievements, Heat settlement and submissions. A practice clear cannot unlock the Level 10 stage transition.

## Local economy under review

Keep Levels 1–20 on their existing reward schedule. For subsequent chapters, apply the following local-only table.

| Source | Amount |
| --- | --- |
| Eight ordinary first clears | 10 / 15 / 20 each for one / two / three stars |
| Two boss first clears | 50 each |
| Chests at positions 3, 7, 10 | 15, 25, 40 |
| Full chapter with chests | 260–340 |

Logical first-clear and chest identities follow the level across versions and assistance. Run receipts prevent replay of settlement. Compare against lifetime stars to pay only the unpaid eligible tier difference. Existing clears never receive migration credits. A recovered Level 7 clear also suppresses the golden bonus even when the device lacks the original receipt. Above 20, golden pairs retain the move effect only. No repeat coins, reward doubling or extra chest inventory. Claim unions cannot mint verified currency. Device-local coins stay separate on each installation. Concurrent offline local earnings are not transferable. Paid, referral and promotional settlement still require existing trusted services. No changes to the six-character referral alias or incentives.

Run `dart tool/simulate_campaign.dart` for the deterministic recall model. This simulation budgets three seconds per move, drops swapped knowledge, limits retries and omits energy wait time. It estimates difficulty and currency flow, not human completion rates.

| Recall | Clears | First try | Failures | Flash spend | Closing local coins |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 | 74 | 53 | 57 | 0 | 5,965 |
| 4 | 1,000 | 866 | 207 | 0 | 35,440 |
| 8 | 1,000 | 1,000 | 0 | 0 | 38,035 |
| 16 | 1,000 | 1,000 | 0 | 0 | 38,095 |
| 16 with Flash after misses | 1,000 | 1,000 | 0 | 12,900 | 25,195 |
| 24 | 1,000 | 1,000 | 0 | 0 | 38,095 |

No advertising or purchases were needed by the four-slot model. The weakest model stalled at Level 75 and stronger models accumulated a large surplus. Review both with human cohorts before approving production balancing.

## Migration and recovery

1. Validate v1 before conversion. Keep identity, inventory, keys, balances, claims, achievements, existing transactions, historical best scores and unfinished runs. A completed Level 20 opens 21. An unlock without a clear stays at 20. Save rules, exact configuration, mode, assistance and Heat choice with the run. Resume a pre-migration run on its original board.
2. Write local v2 through the serialized atomic repository. Preserve the first valid source as .v1 and the previous generation as .bak. Beyond 20, write content-addressed chapter files before replacing the root. Verify each page and the expanded save checksum when loading. Prune superseded pages only after the new root is committed. Deletion includes the old snapshot, backups, temporary files and chapter pages.
3. Both mobile and HPE use authenticated POST /campaign-sync. Configure MFLIP_CAMPAIGN_URL with the approved HTTPS origin. MFLIP_PC_CAMPAIGN_URL takes precedence on PC when set. Local QA uses loopback and emulator credentials only. No direct Firestore dependency is required on HPE. Without the endpoint, play and local saves remain available.
4. A server transaction derives ownership from the verified token, imports the original v1 progression into phase5Progress/{uid}/chapters/{chapter}, retains the original parent data and adds the campaignV2 marker. Publish compatible rules **before** any authorized migration. The marker blocks subsequent legacy writes. Require an upgraded client for sync once migrated. A rollback must preserve the v2 data and write barrier. Never reset a live account to its older parent snapshot.
5. Upload sparse chapters in ascending order. Server validation restricts fields, chapter membership, time and score bounds and prerequisites. Derive the frontier from clears. Merge best comparable results and claims monotonically. Pull at most six changed chapters per response with increasing revisions. Interrupted requests can be replayed. These records cannot prove competitive eligibility, purchases or referral qualification. Account deletion recursively removes chapter documents. No production rollout was performed.
6. Campaign data and receipts scale with actual play history. The local repository still serializes and validates visited data and cold sync may revisit all populated chapters. The maximum-ID checks exercise sparse arithmetic, not billions of stored records. Profile very large dense histories before release.

## Verification and interpretation

- `flutter pub get --enforce-lockfile`, an offline clean npm install from a temporary copy of server/wallet/package*.json, `dart run tool/check_engine_boundary.dart`, `dart format --output=none --set-exit-if-changed lib test integration_test tool`, `flutter analyze --no-pub --fatal-infos --fatal-warnings` and `flutter test --no-pub --concurrency=3 -r expanded`. No dependency changes. An initial navigation test used pumpAndSettle on a perpetually animated map. Bounded pumps now check each navigation change. Full Flutter suite passed 171 tests.
- In server/wallet run `npm test` with FIRESTORE_EMULATOR_HOST set to a local emulator and MFLIP_REFERRAL_EMULATOR=1. All 36 passed, zero skipped. Includes concurrent page merging, old client rejection, deletion, historical challenges and referral settlement races. Tests also cover interrupted local migration, corrupt pages, held input, max-ID navigation, practice isolation and the legacy 24-vault Level 10 snapshot.
- 50,000 distinct canonical configurations, split between early IDs and a high-ID stride, yielded 25,000 easy, 12,500 moderate, 7,500 challenging and 5,000 guardians. All ten even vault counts appeared. Forced rejection exercised the eight-attempt fallback. A solver completed 10,000 distinct boards with three stars across Heat tiers, 5,637 swaps, 3,333 Flash previews and 4,690 frost cracks. It checked cue locks and board reconciliation. The solver sees relic identities and tests structural reachability. Timed human win rates remain unknown.
- On a physical Samsung SM-A127F, a timed, instrumented profile driver played Levels 1–11, declined Heat auto-match and used the tutorial Flash. The five designated Bronze unlocks were recorded in 114.3 seconds from the second Level 1 start through the Level 11 clear. mFirst Flip, mWarmup, mTriple Chain, mFlash Spark and mMimic Slayer were earned through the engine. The 120-second sample recorded 6,720 frame intervals (about 56/s including transitions). These are automated device observations. Human onboarding and sustained Android 60 FPS remain open.
- QA round trip used a disposable emulator-authenticated account, a local campaign endpoint over ADB reverse, and the Firestore emulator. Samsung reached 21 with 60 stars. Official HPE recovered that progress then cleared 21 for 22 and 63 stars. After force-stop Samsung recovered 22/63 while resuming the identical saved Level 21 first pick in awaitingSecondPick. The PC restart converged on the same canonical campaign digest. Local balances stayed 3,100 Samsung and 520 HPE. This exercises the authenticated transport without making a live provider claim. The local services and USB reverse mappings were closed afterward.
- Official Google Play Games developer emulator with HPE_EXPERIENCE, isolated profile build, 1,200 seconds. An instrumented QA driver cycled 10, 15, 250 and 500. For a manual v2 run use the existing integration_test/pc_soak_test.dart profile target with `--dart-define=MFLIP_SOAK_V2=true` and the Phase 9 resizing procedure. The automatic driver and device captures are outside Git. The run predates final storage, sync and reward guard refinements and measures gameplay rendering.
- The HPE sample recorded 70,043 intervals at 58.37 FPS, median and p95 16.667 ms, flip sample 58.17 FPS, boss-turn sample 59.10 FPS. Frame phases are sampled in batches. There were 72 runs, 72 Flash uses, 142 boss swaps, three resizes and zero visual mismatches in 1,565 reconciliations. No crash observed. RSS went from about 250 MiB at 15 seconds to 261 MiB at the end and peaked at 264 MiB. The instrumentation also retains samples. One interval exceeded one second. Its cause is unresolved. Do not sign off zero freezes, leak freedom or sustained 60 FPS on this evidence.

## Release gates

Hold checkpoint pending review of the actual device captures and the timing outlier. Keep all previous gates, including production economy and entitlement approval, trusted competitive validation, referral attribution, hosting, platform provider checks, physical performance, privacy and deletion policy, Apple authentication, Crashlytics and signing. Review old-client write rejection, deletion recovery, dense history cost, real-provider migration and backups in staging before any production activation. No live rewards, public leagues, advertising, billing, telemetry, provider deployment or store submission. No Phase 11B, 12 or 13 work.

## Focused acceptance follow-up

### HPE interval investigation

The original profile harness stored an aggregate count over one second without individual timestamps or frame phases for outliers. The retained final samples cannot identify which operation was involved. The PC branch passed no SaveSession and had no campaign cloud transport. Campaign serialization and synchronization were absent from that path. The aggregate cannot distinguish gameplay, rendering and emulator scheduling.

Reproduction used the same installed QA app on the official HPE guest. A first attempt polled SurfaceFlinger from Windows. Polls took longer than the 127-frame buffer at times, so apparent multi-second gaps are inconclusive. A second pass polled inside the guest and deduplicated the Android SurfaceView presentation timestamps. All 120 successive snapshots overlapped across 67.32 seconds, including boss play and three window resizes (1280×720, 2560×1440 and back to 1728×1080). 3,238 distinct presentation times, p95 42.46 ms, maximum 518.55 ms near the change to 1440p. No interval over one second in that sample. These are compositor presentations, a different measure from the original Flutter vsync intervals. The shorter hitch deserves further investigation. There is no confirmed root cause for the original outlier. No rendering or gameplay change was made based on it.

### Two-slot assisted run

Run `dart tool/simulate_campaign.dart --assist`. Preserve the earlier model's ten attempts per level, initial memory cap, RNG sequence, no Flash spending and no energy wait simulation. Feed actual completed outcomes to PerformanceHistory and accept each offered option. The tip cannot change the algorithm and the longer peek cannot expand its two-slot memory. At 75 the first three tries, longer peek and extra moves failed. Full Assist on attempt six succeeded. The model cleared 104 levels, 61 on first try, with 125 total losses, 6,865 closing coins and zero spend. It stalled on 105. No purchases, ad rewards or paid boosters. This is one reproducible model, not a general difficulty guarantee.

### Dense history

Run `flutter test --no-pub tool/dense_test.dart -r expanded` separately from ordinary CI. The opt-in Windows Flutter test uses 10,000 actual generated configurations, synthetic clears, 32-character run IDs, first-attempt, energy and settlement receipts, all available chest claims and a real temporary filesystem. It measures the HTTP client against a loopback response simulator and exercises the map with a widget tester. It does not measure production latency, physical-device frame times or Firestore throughput.

- The original attempt exceeded the 30-second test deadline during the initial per-chapter write. Dense histories now use a checksummed immutable history file and redundant copy behind an atomic root once the generated record count reaches 500. Previous sparse chapter saves remain readable. Unchanged checkpoints reuse a detached history snapshot. Changes to existing scores, receipt removals, restore, merges, achievements and new claims invalidate it. Cached root reuse checks on-disk bytes before rotating the backup. Erasure covers both representations. The history file remains proportional to played content.
- The final populated benchmark took 504 ms to capture and 2,169 ms to write initially. Subsequent unchanged captures took 0–1 ms. Writes took 202, 121, 117, 173 and 213 ms. Cold load and restore took 608 ms. Four files occupied 6,380,436 bytes before changing history. Adding another attempt receipt required 2,453 ms including capture. Snapshot RSS samples ranged from 145 MiB after generation to 211 MiB after map navigation, including the test fixture, local HTTP simulator and Flutter runtime. No leak conclusion follows from these samples.
- The client reuses a connection pool only for the current authenticated exchange and closes it on exit. Initial loopback exchange took 16,082 ms for 1,000 chapter uploads and 167 pulls. Largest reply 6,421 bytes. An unchanged exchange required one pull and 1,140 ms. A one-level upgrade required one chapter upload and one pull in 1,028 ms. Transfers are bounded per request. Cold exchange request count and warm hashing work still grow with populated chapters. No server or security policy changed.
- Map totals are cached until progress changes. First widget frame plus pump took 3,343 ms, previous chapter 891 ms and return to current 365 ms on this test host. 10,000 cached summary assertion pairs took 130 ms. The widget timings include test harness work and cannot establish on-device responsiveness.
- Targeted verification passed 29 related regression tests, then both dense benchmark cases and all five migration cases on the final storage path. Overlapping tests are counted separately by run. No repeat of the full campaign suite, provider verification or 20-minute soak.
- **HOLD dense-history performance sign-off.** The file-count problem was materially reduced. Full history changes and cold transfers still have substantial costs. Profile changed-history writes and synchronization on release hardware before accepting responsiveness at this scale. Retain all existing release gates.

## Incremental persistence and transport optimization

This follow-up supersedes the earlier dense-history timings. The original HPE outlier remains unexplained. The owner deferred zero-freeze and physical sustained frame-rate sign-off to Phase 11B. No gameplay rendering change was made.

### Durability

Previously, changing the receipt count invalidated the entire frozen campaign, sorted the full receipt set and regenerated both history copies. At 100 generated records, saves now use a content-addressed base with a cumulative overlay in the checksummed root. The overlay stores up to 256 changed level IDs and 256 receipt keys, including explicit removals. It also carries the frontier, affected claims and current achievement ownership. Existing small saves, sparse chapter files and pre-overlay dense files remain readable. On reload, rebuild tracking from the committed overlay. If either bound is crossed, compact into a new base. A new full base is encoded and hashed in a native worker isolate. File operations stay serialized through the repository queue.

A save completes only after flushing the required temporary files and renaming the root. The previous valid root and its referenced history remain recoverable. Redundant history content is checksum-verified before repair. A checksum detects corruption but does not confer authority over wallet balances. Deletion covers existing temporary files, old generations, immutable pages and the redundant copy. Regression scenarios include interrupted root and segment writes, damaged shared history, receipt removal, same-level upgrade, compaction, recovery and erasure.

Remaining cost is real. An unchanged base is still read and compared before rotating the backup. Initial snapshot construction, compaction, cold hydration and full sync still do work proportional to stored history. A first 10,000-level capture took 516 ms plus 1,135 ms for base creation and durable write in a single observation. Ordinary record updates avoid full reserialization. These measurements do not establish constant-time behavior at arbitrary scale.

### Transport

The authenticated endpoint accepts the legacy single chapter format and an ordered batch of up to 32 chapters. Default client limits are 32 chapters (at most 320 level IDs) and 60 KiB per message, configurable down to one chapter and 16 KiB. The server retains the 64 KiB ingress ceiling, validates every item, rejects duplicate or unsorted chapter numbers, reads all target pages before writing and merges the entire batch transactionally. Per-page revisions still increase only on changes. Pulls allow the caller to bound chapters and response bytes, retaining the old six-page default for older callers. Only acknowledged uploads are skipped on retry. Restart may replay earlier batches safely. The download cursor advances after the complete merge. Original legacy client write barriers, authenticated UID derivation, wallet isolation and account deletion apply.

Session change stamps remove repeated whole-campaign JSON comparisons and the client yields between groups of warm hash checks. A warm exchange still walks local chapters and assembles a merged snapshot. The 10,000-level request count went from 1,167 to 64, a 94.5% reduction. One-level updates still need one upload and one pull. The server requires a coordinated compatible rollout before a new client may use this protocol. No deployment was performed.

### Repeated host benchmark

Run `flutter test --no-pub tool/dense_test.dart -r expanded`. Each size uses populated generated boards, 32-character attempt IDs, energy and reward receipts and milestone claims. All tables use milliseconds, median / maximum. Seven samples per receipt, score upgrade or checkpoint, five per recovery or widget action and three per sync case. Maximum is the observed tail, not an estimated p95. Totals are measured independently from their components.

| Clears | Receipt capture | Receipt write | Receipt total | Level capture | Level write | Level total |
|---:|---:|---:|---:|---:|---:|---:|
|100|0.43 / 135.84|78.55 / 275.32|79 / 330|0.48 / 0.88|106.95 / 137.15|108 / 138|
|1,000|0.26 / 0.90|73.32 / 98.88|74 / 99|0.38 / 0.77|68.24 / 87.99|69 / 89|
|10,000|0.19 / 0.80|93.33 / 193.04|94 / 194|0.20 / 0.75|96.66 / 180.24|97 / 180|

| Clears | Checkpoint | Cold recovery | Local bytes | RSS populated / restored / synced / map (MiB) |
|---:|---:|---:|---:|---:|
|100|121 / 147|68 / 168|64,676|127 / 163 / 141 / 215|
|1,000|68 / 86|98 / 179|633,152|221 / 215 / 218 / 223|
|10,000|94 / 200|756 / 879|6,382,388|226 / 263 / 262 / 258|

| Clears | Cold exchange | Idle | One level | Initial POST / pull | Largest initial request / reply bytes | One level request / reply bytes |
|---:|---:|---:|---:|---:|---:|---:|
|100|92 / 337|50 / 113|71 / 91|1 / 1|10,971 / 10,342|1,115 / 1,101|
|1,000|308 / 1,189|131 / 299|201 / 342|4 / 4|35,549 / 33,447|1,130 / 1,118|
|10,000|1,650 / 2,082|396 / 409|337 / 393|32 / 32|36,029 / 33,929|1,145 / 1,135|

| Clears | First map frame and pump | Previous chapter | Return to current |
|---:|---:|---:|---:|
|100|384 / 3,700|288 / 2,493|310 / 766|
|1,000|378 / 611|262 / 410|290 / 367|
|10,000|270 / 323|194 / 200|229 / 333|

The prior 10,000-level receipt update took 2,453 ms, unchanged checkpoint median 173 ms, recovery 608 ms and initial loopback sync 16,082 ms. Recovery increased to a 756 ms median. The simulated server uses ASCII JSON and real loopback HTTP. Firestore behavior is verified separately against the emulator. RSS includes the runner, retained fixtures, local server and graphics. Widget timings include framework startup, test interaction and synthetic clock pumps. They do not measure hardware animation FPS. Early benchmark attempts overlapped and stalled comparing large sets using the generic test matcher. The final run used exact length and hash-set membership comparisons outside the recovery timer.

### Map verification

Level totals now update by the change in stars on each local or merged record. The heading remains fully shown when a small centering offset would have clipped it and the current node fits. Locks sit above the label band and longer exact IDs use a wider backing. Semantics preserve the full level number. Reproduce the opt-in Windows widget captures with FLUTTER_ROOT set and `flutter test --no-pub --dart-define=MFLIP_MAP_CAPTURE=<existing-directory> test/widgets/large_map_labels_test.dart`. These use synthetic level frontiers and loaded fonts. They are Flutter renders, not device captures.


### Final verification of this pass

175 Flutter regressions and 36 server tests passed (211 combined), including Firestore emulator transactions. The six opt-in benchmark cases are separate. Static analysis, formatting, engine isolation, Flutter dependency locking, unchanged npm lock verification and Git whitespace checks passed. No production activation. Recommend owner review for the Phase 10D QA checkpoint. Keep rollout and release hardening gated.
