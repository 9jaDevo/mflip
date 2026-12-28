part 'legacy.dart';

enum AchievementRarity {
  bronze(10),
  silver(25),
  gold(50),
  platinum(100);

  const AchievementRarity(this.points);
  final int points;
}

enum Achievement implements VaultBadge {
  firstFlip(
    'm_first_flip',
    'mFirst Flip',
    'Clear Level 1',
    AchievementRarity.bronze,
    firstHour: true,
  ),
  warmup(
    'm_warmup',
    'mWarmup',
    'Match 25 total pairs',
    AchievementRarity.bronze,
    firstHour: true,
  ),
  tripleChain(
    'm_triple_chain',
    'mTriple Chain',
    'Reach a 3× combo',
    AchievementRarity.bronze,
    firstHour: true,
  ),
  flashSpark(
    'm_flash_spark',
    'mFlash Spark',
    'Use Flash Peek',
    AchievementRarity.bronze,
    firstHour: true,
  ),
  mimicSlayer(
    'm_mimic_slayer',
    'mMimic Slayer',
    'Defeat Vault Mimic I at Level 5',
    AchievementRarity.bronze,
    firstHour: true,
  ),
  goldenTouch(
    'm_golden_touch',
    'mGolden Touch',
    'Earn three stars on three levels',
    AchievementRarity.bronze,
  ),
  keyHunter(
    'm_key_hunter',
    'mKey Hunter',
    'Open a milestone chest',
    AchievementRarity.bronze,
  ),
  flexStarter(
    'm_flex_starter',
    'mFlex Starter',
    'Share your first branded card',
    AchievementRarity.bronze,
  ),
  dailyReturn(
    'm_daily_return',
    'mDaily Return',
    'Claim the Day 2 login reward',
    AchievementRarity.bronze,
  ),
  chainBreaker(
    'm_chain_breaker',
    'mChain Breaker',
    'Unlock 10 chained boxes',
    AchievementRarity.silver,
  ),
  frostbite(
    'm_frostbite',
    'mFrostbite',
    'Crack 15 frost-sealed boxes',
    AchievementRarity.silver,
  ),
  streakKeeper(
    'm_streak_keeper',
    'mStreak Keeper',
    'Reach Tier 3 Vault Heat',
    AchievementRarity.silver,
  ),
  bossSlayer(
    'm_boss_slayer',
    'mBoss Slayer',
    'Defeat Runic Sentinel at Level 10',
    AchievementRarity.silver,
  ),
  cobaltCrusher(
    'm_cobalt_crusher',
    'mCobalt Crusher',
    'Defeat Cobalt Mimic II at Level 15',
    AchievementRarity.silver,
  ),
  weekWarrior(
    'm_week_warrior',
    'mWeek Warrior',
    'Complete a seven-day login streak',
    AchievementRarity.silver,
  ),
  relicHoarder(
    'm_relic_hoarder',
    'mRelic Hoarder',
    'Collect 5,000 lifetime coins',
    AchievementRarity.silver,
  ),
  leagueClimber(
    'm_league_climber',
    'mLeague Climber',
    'Promote in a weekly league',
    AchievementRarity.silver,
  ),
  wardenBane(
    'm_warden_bane',
    'mWarden Bane',
    'Defeat Obsidian Warden at Level 20',
    AchievementRarity.gold,
  ),
  chainLegend(
    'm_chain_legend',
    'mChain Legend',
    'Reach a 3.5× combo with six pairs',
    AchievementRarity.gold,
  ),
  chapterPerfection(
    'm_chapter_perfection',
    'mChapter Perfection',
    'Earn three stars on Levels 1–10',
    AchievementRarity.gold,
  ),
  rushChampion(
    'm_rush_champion',
    'mRush Champion',
    'Clear Weekend Boss Rush',
    AchievementRarity.gold,
  ),
  vaultTycoon(
    'm_vault_tycoon',
    'mVault Tycoon',
    'Collect 25,000 lifetime coins',
    AchievementRarity.gold,
  ),
  topContender(
    'm_top_contender',
    'mTop Contender',
    'Finish in the top 10 of a weekly league',
    AchievementRarity.gold,
  ),
  flipChampion(
    'm_flip_champion',
    'mFlip Champion',
    'Earn three stars on the first 20 campaign levels',
    AchievementRarity.platinum,
  ),
  noCrutches(
    'm_no_crutches',
    'mNo Crutches',
    'Defeat Runic Sentinel using zero boosters',
    AchievementRarity.platinum,
    hidden: true,
  ),
  flawlessVault(
    'm_flawless_vault',
    'mFlawless Vault',
    'Clear a 5×4 or 6×4 board with zero mismatches',
    AchievementRarity.platinum,
    hidden: true,
  ),
  oneSecondClutch(
    'm_one_second_clutch',
    'mOne-Second Clutch',
    'Win a ranked level with one second remaining',
    AchievementRarity.platinum,
    hidden: true,
  ),
  unshakable(
    'm_unshakable',
    'mUnshakable',
    'Survive three boss swaps without Flash or Shield',
    AchievementRarity.platinum,
    hidden: true,
  );

  const Achievement(
    this.id,
    this.label,
    this.description,
    this.rarity, {
    this.hidden = false,
    this.firstHour = false,
  });
  @override
  final String id, label, description;
  @override
  final AchievementRarity rarity;
  @override
  final bool hidden;
  final bool firstHour;
  @override
  bool unlocked(Set<String> ids) => ids.contains(id);
  String displayName(Set<String> ids) =>
      hidden && !unlocked(ids) ? 'm???' : label;
  String? displayCondition(Set<String> ids) =>
      hidden && !unlocked(ids) ? null : description;
}

int vaultGamerscore(Set<String> ids) => allBadges
    .where((item) => item.unlocked(ids))
    .fold(0, (points, item) => points + item.rarity.points);

class AchievementEvidence {
  const AchievementEvidence({
    this.clears = const {},
    this.perfect = const {},
    this.pairs = 0,
    this.chains = 0,
    this.frost = 0,
    this.combo = 0,
    this.heat = 0,
    this.login = 0,
    this.earned = 0,
    this.placement,
    this.flash = false,
    this.chest = false,
    this.shared = false,
    this.promoted = false,
    this.rush = false,
    this.sentinelWithoutBoosters = false,
    this.flawless = false,
    this.clutch = false,
    this.unshakable = false,
  });
  final Set<int> clears, perfect;
  final int pairs, chains, frost, combo, heat, login, earned;
  final int? placement;
  final bool flash,
      chest,
      shared,
      promoted,
      rush,
      sentinelWithoutBoosters,
      flawless,
      clutch,
      unshakable;
  bool get chapterOne =>
      perfect.where((id) => id >= 1 && id <= 10).length == 10;

  Iterable<Achievement> get qualified => Achievement.values.where(
    (item) => switch (item) {
      Achievement.firstFlip => clears.contains(1),
      Achievement.warmup => pairs >= 25,
      Achievement.tripleChain => combo >= 5,
      Achievement.flashSpark => flash,
      Achievement.mimicSlayer => clears.contains(5),
      Achievement.goldenTouch => perfect.length >= 3,
      Achievement.keyHunter => chest,
      Achievement.flexStarter => shared,
      Achievement.dailyReturn => login >= 2,
      Achievement.chainBreaker => chains >= 10,
      Achievement.frostbite => frost >= 15,
      Achievement.streakKeeper => heat >= 3,
      Achievement.bossSlayer => clears.contains(10),
      Achievement.cobaltCrusher => clears.contains(15),
      Achievement.weekWarrior => login == 7,
      Achievement.relicHoarder => earned >= 5000,
      Achievement.leagueClimber => promoted,
      Achievement.wardenBane => clears.contains(20),
      Achievement.chainLegend => combo >= 6,
      Achievement.chapterPerfection => chapterOne,
      Achievement.rushChampion => rush,
      Achievement.vaultTycoon => earned >= 25000,
      Achievement.topContender =>
        placement != null && placement! >= 1 && placement! <= 10,
      Achievement.flipChampion =>
        chapterOne && perfect.where((id) => id >= 11 && id <= 20).length == 10,
      Achievement.noCrutches => sentinelWithoutBoosters,
      Achievement.flawlessVault => flawless,
      Achievement.oneSecondClutch => clutch,
      Achievement.unshakable => unshakable,
    },
  );
}

class AchievementProgress {
  const AchievementProgress(
    this.achievement, {
    this.earnedDate,
    required this.unlocked,
    required this.current,
    required this.target,
  });
  final VaultBadge achievement;
  final DateTime? earnedDate;
  final bool unlocked;
  final int current, target;
  String get name =>
      achievement.hidden && !unlocked ? 'm???' : achievement.label;
  String? get description =>
      achievement.hidden && !unlocked ? null : achievement.description;
}
