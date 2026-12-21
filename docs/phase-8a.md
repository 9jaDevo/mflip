# Phase 8A

Blueprint v3.0 section 7.2 controls the launch catalog. The typed catalog in
lib/features/profile/achievements.dart is the mapping manifest for all 28
stable IDs and their exact display names. Register those names and visibility
settings in the provider console. Supply a JSON object keyed by the internal
m_ IDs through MFLIP_PGS_ACHIEVEMENTS. Values are the corresponding Play Games
achievement IDs issued by the QA project. Apple Game Center IDs and publisher
approval are pending. Gamerscore is computed locally from unique unlock IDs.

Five first-hour targets are First Flip, Warmup, Triple Chain, Flash Spark,
and Mimic Slayer. Triple Chain uses the 3× scoring multiplier (five
consecutive pairs). One-Second Clutch uses one whole second remaining on the
score timer. Pre-Phase 8 runs without complete evidence cannot retroactively
qualify for hidden awards that require proof throughout the run. Campaign
stars and chests can qualify retroactively. Lifetime counters start recording
with Phase 8A. Coin counters count earned grants and exclude starting and
purchased balances. Server-confirmed league placement covers the most recently
closed week. Branded share and Weekend Boss Rush have typed completion hooks.

## Provisioning

- Use a dedicated unpublished Play Games Services QA project and test account.
  Register the package and signing certificate fingerprint for the QA build.
- Set Gradle properties mflipPgsProjectId and mflipPgsWebClientId from the QA
  Play Console configuration. The web OAuth client ID is a public identifier.
  Configure the OAuth secret only in the isolated Firebase project and enable
  its Play Games provider. Supply isolated Firebase build configuration.
- Link from Platform profile. Firebase verifies the single-use code and
  rejects credentials linked to another UID. For recovery on an unused QA
  installation, opt in with MFLIP_PLATFORM_RECOVERY_QA=true. This defers
  anonymous Firebase sign-in while the player chooses recovery. Recovery uses
  Firebase credential sign-in, which can create a Firebase user if the
  credential was never linked. The app rejects that new session and signs it
  out before binding it to local progress. Continue as guest restores
  anonymous startup behavior. Existing local and Firebase owners cannot use this flow to
  replace their account. Wallet and entitlements continue to resolve by UID.
- Configure all 28 external IDs before testing achievement upload. The
  explicit sync action verifies ownership again before delivery and saves
  acknowledgments after provider success. Campaign cloud sync retries the
  local achievement set opportunistically. Native provider sync requires an
  explicit action in this phase.
- Sidekick eligibility and exposure are controlled by Google Play. The
  app opens the supported native achievement overlay and suspends Flame and
  sound when the app loses focus. QA verified dismissal of the native
  achievements overlay on Android. Actual Play Games Sidekick remains
  unverified.
- Game Center proof and platform statistics have typed integration contracts.
  QA titles are read from the private settlement store and filtered against
  server time, with mClown of the League additionally filtered by local preference.
  A trusted job can read closed-week verified Daily Vault scores. Game Center requires a signed entitlement and an
  identity verification service. Title issuance and platform score submission
  require trusted server jobs. Only verified settlement records are eligible.
  Campaign client scores and Assist results are ineligible.
- Promotional URLs have an Android and iOS handoff. All three known events
  currently display their unavailable state. Event publication and Level Up
  enrollment require separate Play Console verification.

Preserve all Phase 6 and 7 production gates. Do not upload provider credentials,
turn on live billing or advertising, or enable public leaderboards for QA.

## Production release gates

- Authoritative wallet recovery passed on a clean Android QA installation.
  Initial QA requests reached the eight-second client deadline. After the
  independent ledger reads were parallelized within the same transaction, the
  final recovery returned in 6.85 seconds. Production still requires latency
  verification across cold starts and representative networks.
- Apple Game Center still requires signed platform configuration, server-side
  identity proof verification and device QA.
- Google-hosted competition still requires provider configuration, verified
  server submissions and end-to-end QA. The existing Daily Vault validation
  and closed-week score contract remain in place.

## External achievement mapping

Use the internal ID as the JSON key and replace the value with the ID issued
by the isolated provider console. Register the four hidden Platinum entries
as hidden. Platform point scales are separate from local Vault Gamerscore.

| Internal ID | Blueprint display name | Rarity |
| --- | --- | --- |
| `m_first_flip` | mFirst Flip | Bronze |
| `m_warmup` | mWarmup | Bronze |
| `m_triple_chain` | mTriple Chain | Bronze |
| `m_flash_spark` | mFlash Spark | Bronze |
| `m_mimic_slayer` | mMimic Slayer | Bronze |
| `m_golden_touch` | mGolden Touch | Bronze |
| `m_key_hunter` | mKey Hunter | Bronze |
| `m_flex_starter` | mFlex Starter | Bronze |
| `m_daily_return` | mDaily Return | Bronze |
| `m_chain_breaker` | mChain Breaker | Silver |
| `m_frostbite` | mFrostbite | Silver |
| `m_streak_keeper` | mStreak Keeper | Silver |
| `m_boss_slayer` | mBoss Slayer | Silver |
| `m_cobalt_crusher` | mCobalt Crusher | Silver |
| `m_week_warrior` | mWeek Warrior | Silver |
| `m_relic_hoarder` | mRelic Hoarder | Silver |
| `m_league_climber` | mLeague Climber | Silver |
| `m_warden_bane` | mWarden Bane | Gold |
| `m_chain_legend` | mChain Legend | Gold |
| `m_chapter_perfection` | mChapter Perfection | Gold |
| `m_rush_champion` | mRush Champion | Gold |
| `m_vault_tycoon` | mVault Tycoon | Gold |
| `m_top_contender` | mTop Contender | Gold |
| `m_flip_champion` | mFlip Champion | Platinum |
| `m_no_crutches` | mNo Crutches | Platinum |
| `m_flawless_vault` | mFlawless Vault | Platinum |
| `m_one_second_clutch` | mOne-Second Clutch | Platinum |
| `m_unshakable` | mUnshakable | Platinum |
