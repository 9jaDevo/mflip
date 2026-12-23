# Phase 13B — Legacy achievements

Based on main `cff6c49c6226c16bd387c7482ed831b7d33a75a8` (phase-13a-ux-branding-monetization, 192 Flutter and 42 server tests previously accepted). Isolated QA only.

## Catalogue

The existing 28 Core entries keep their original IDs, conditions, art, external sync and 1,090 points. Legacy adds 5 Bronze, 7 Silver, 7 Gold and 5 Platinum for 1,075 more. The shared VaultBadge presentation and set-based score use 52 entries worth 2,165. Platform registration and pending provider uploads remain Core-only.

| Badge | Requirement | Rarity | Points |
|---|---|---|---:|
| mVault Explorer | Clear campaign Level 50 | bronze | 10 |
| mCrypt Conqueror | Clear campaign Level 100 | silver | 25 |
| mRelic Master | Clear campaign Level 250 | gold | 50 |
| mDungeon Conqueror | Clear campaign Level 500 | gold | 50 |
| mVault Legend | Clear campaign Level 1000 | platinum | 100 |
| mImmortal | Clear campaign Level 2500 | platinum | 100 |
| mEternal Sovereign | Clear campaign Level 5000 | platinum | 100 |
| mPrecision | 10 distinct perfect campaign boards | bronze | 10 |
| mPerfectionist | 50 distinct perfect campaign boards | silver | 25 |
| mFlawless Legend | 100 distinct perfect campaign boards | gold | 50 |
| mGuardian Hunter | 25 distinct campaign boss clears | bronze | 10 |
| mGuardian Conqueror | 100 distinct campaign boss clears | silver | 25 |
| mGuardian Nemesis | 500 distinct campaign boss clears | gold | 50 |
| mFortnight Warrior | 14 consecutive active UTC days | bronze | 10 |
| mDedicated | 30 consecutive active UTC days | silver | 25 |
| mUnrelenting | 90 consecutive active UTC days | gold | 50 |
| mEternal Loyalty | 365 consecutive active UTC days | platinum | 100 |
| mDaily Devotee | 30 verified Daily Vault dates | bronze | 10 |
| mDaily Veteran | 100 verified Daily Vault dates | silver | 25 |
| mDaily Master | 200 verified Daily Vault dates | gold | 50 |
| mDaily Sovereign | 365 verified Daily Vault dates | platinum | 100 |
| mRelic Collector | 10000 pairs on distinct first clears | silver | 25 |
| mRelic Guardian | 50000 pairs on distinct first clears | silver | 25 |
| mRelic Sovereign | 100000 pairs on distinct first clears | gold | 50 |

## Evidence, ownership and migration

- Use the existing campaign level ID once across rules, assisted and standard records. A positive completion record is required even when later levels are unlocked. Level progress uses completed count capped below the threshold until the target is actually cleared. Boss levels end in 5 or 0. First clears count the board's full canonical pairs including assisted clears. Historical v1 board sizes take precedence over regenerated versions when both exist. Practice, losses, abandoned attempts and replays cannot add another board's worth of pairs.
- A clean replay can still qualify an imperfect level once. Require complete standard evidence, zero misses, zero booster uses and no Heat automatic match. Existing three-star records are insufficient. Preserve at most 100 distinct perfect IDs per device. Further IDs cannot change ownership after the highest award.
- Existing local save and incremental journal accept missing fields. Rebuild aggregate boss and pair counts while applying existing records, then update on changed records only. Compute pair counts without constructing boards. No new full campaign scan per move. Core three-star evidence keeps three later examples plus the first twenty. Migration evaluates silently. New gameplay milestones use the existing unlock and share surfaces. The profile, rarity-filtered gallery, achievement details and PNG exporter use the same vector dies. Private alias fallback and hidden Core masking remain in place.
- Authenticated chapter exchange unions perfect evidence from ranked records in each ten-level page. Clients derive ownership from the merged records and server summaries. They cannot upload Legacy awards or activity counters through v2. No new per-tap requests. Campaign evidence follows the existing offline trust model, not independent replay verification. These awards confer no wallet value or competitive eligibility.
- One private activity document below phase5Progress/{uid}/legacy/activity is covered by existing recursive deletion. Transactional updates use server UTC only. One newly synced first clear from gameplay or a verified Daily can qualify a day. No launch-only credit. Replays, repeated chapter uploads and clock rollback do not extend streaks. Only the latest new clear is marked in memory. Offline clears keep campaign progress but cannot establish historical dates. Sync credits the server acceptance day at most once and a restart before sync may lose day eligibility. No offline backdating.
- Verified Daily dates come from the existing server replay and settlement path. The activity summary records best streak and Daily count capped at 365, with UTC threshold dates. Gaps restart the current streak without reversing awards. The gallery shows progress toward the best run. No retrospective inference of perfect boards, activity dates, or verified Daily counts from ordinary scores, logins or balances. Only reliable server award dates are shown.

## Synthetic progression

Generated v2 configurations with synthetic wins, alternating standard clean clears and assisted clears. These are deterministic test records, not human gameplay or estimates of time to earn. The replay subset duplicates the first 249 clears. No Daily or streak data in this simulation.

| Level | Pairs | Bosses | Legacy earned |
|---:|---:|---:|---:|
| 20 | 86 | 4 | 1 |
| 35 | 160 | 7 | 1 |
| 50 | 229 | 10 | 2 |
| 100 | 546 | 20 | 4 |
| 250 | 1852 | 50 | 7 |
| 500 | 3798 | 100 | 9 |
| 1000 | 7678 | 200 | 10 |
| 2500 | 19401 | 500 | 13 |
| 5000 | 38867 | 1000 | 14 |

## Verification

- 67 Flutter tests passed across legacy, profile UI, share cards, Phase 8, saves, HTTP synchronization and campaign tests. Includes immediately below and exactly at each threshold, deduplication, persistence, synthetic 100,000-pair evidence, high ID 2,147,483,647, assisted and practice isolation, misses, Flash and Heat, and PNG decode. Static analysis, formatting, Pure Dart engine and SDK boundary checks passed.
- 12 targeted Node tests passed across endless, campaign, account and sponsor suites with local Firestore. The four endless tests also passed after tightening migration and adding explicit recursive activity deletion verification. Emulator contention logged transaction lock timeouts with successful retries. Includes concurrent synthetic mobile/PC chapter requests, invalid summary rejection and controlled UTC dates with duplicate and rollback checks. No live provider tests or production data.
- Visual evidence is separate from source in mFlip-Phase-13B-review.zip. Isolated Android QA entry point using production widgets with synthetic 5,000 wins, six perfect boards, eight active days and 16 verified-date fixtures. The notice is explicitly triggered for capture. This is not a live account or a manual 5,000-level playthrough. Samsung 720 × 1600 captures: mobile-profile, mobile-core, mobile-legacy, mobile-progress, mobile-platinum, platinum-detail and unlock. The device exporter generated legacy-card.png (1080 × 1350). Official Google Play Games developer emulator 1728 × 1080 captures: pc-start, desktop and badges (QA-only sheet showing all 24 dies). The QA harness and data remain outside Git.
- The regular Profile retains Share Profile, Invite & Earn, account preferences and achievement gallery navigation. Phase 13B capture controls and progression fixtures used a separate local entry point. The app source, platform targets and checkpoint contain none of that harness. Perfect-board requirements in the gallery and badge details disclose the automatic Vault Heat match exclusion.
- Unrelated manual regression, benchmark and provider evidence carried forward.

## Release gates

Retain all earlier gates including physical performance and audio, platform QA, compliance, privacy, attribution, payment verification, sponsorship moderation and production approval. The annual US$1.99 price remains proposed. No new external achievement registrations, deployments or billing changes. Roll out the compatible server before new client fields. Current evidence does not establish real-world retention or live cross-device provider behavior.

## Affected files

- `docs/phase-13b.md`
- `lib/data/cloud/http_campaign_repository.dart`
- `lib/data/models/mflip_save_data.dart`
- `lib/engine/campaign/level_generator.dart`
- `lib/engine/progression/session_progress.dart`
- `lib/features/gameplay/gameplay_screen.dart`
- `lib/features/profile/achievement_tracker.dart`
- `lib/features/profile/achievements.dart`
- `lib/features/profile/achievements_screen.dart`
- `lib/features/profile/legacy.dart`
- `lib/features/profile/player_profile.dart`
- `lib/features/profile/vault_art.dart`
- `lib/features/share/share_card.dart`
- `server/wallet/campaign.mjs`
- `server/wallet/events.mjs`
- `server/wallet/legacy.mjs`
- `server/wallet/test/endless.test.mjs`
- `test/services/legacy_test.dart`
