part of 'achievements.dart';

abstract interface class VaultBadge {
  String get id;
  String get label;
  String get description;
  bool get hidden;
  AchievementRarity get rarity;
  bool unlocked(Set<String> ids);
}

enum LegacyMetric { level, perfect, boss, days, daily, pairs }

enum Legacy implements VaultBadge {
  vaultExplorer(
    'legacy_vault_explorer',
    'mVault Explorer',
    LegacyMetric.level,
    50,
    AchievementRarity.bronze,
  ),
  cryptConqueror(
    'legacy_crypt_conqueror',
    'mCrypt Conqueror',
    LegacyMetric.level,
    100,
    AchievementRarity.silver,
  ),
  relicMaster(
    'legacy_relic_master',
    'mRelic Master',
    LegacyMetric.level,
    250,
    AchievementRarity.gold,
  ),
  dungeonConqueror(
    'legacy_dungeon_conqueror',
    'mDungeon Conqueror',
    LegacyMetric.level,
    500,
    AchievementRarity.gold,
  ),
  vaultLegend(
    'legacy_vault_legend',
    'mVault Legend',
    LegacyMetric.level,
    1000,
    AchievementRarity.platinum,
  ),
  immortal(
    'legacy_immortal',
    'mImmortal',
    LegacyMetric.level,
    2500,
    AchievementRarity.platinum,
  ),
  eternalSovereign(
    'legacy_eternal_sovereign',
    'mEternal Sovereign',
    LegacyMetric.level,
    5000,
    AchievementRarity.platinum,
  ),
  precision(
    'legacy_precision',
    'mPrecision',
    LegacyMetric.perfect,
    10,
    AchievementRarity.bronze,
  ),
  perfectionist(
    'legacy_perfectionist',
    'mPerfectionist',
    LegacyMetric.perfect,
    50,
    AchievementRarity.silver,
  ),
  flawlessLegend(
    'legacy_flawless_legend',
    'mFlawless Legend',
    LegacyMetric.perfect,
    100,
    AchievementRarity.gold,
  ),
  guardianHunter(
    'legacy_guardian_hunter',
    'mGuardian Hunter',
    LegacyMetric.boss,
    25,
    AchievementRarity.bronze,
  ),
  guardianConqueror(
    'legacy_guardian_conqueror',
    'mGuardian Conqueror',
    LegacyMetric.boss,
    100,
    AchievementRarity.silver,
  ),
  guardianNemesis(
    'legacy_guardian_nemesis',
    'mGuardian Nemesis',
    LegacyMetric.boss,
    500,
    AchievementRarity.gold,
  ),
  fortnightWarrior(
    'legacy_fortnight_warrior',
    'mFortnight Warrior',
    LegacyMetric.days,
    14,
    AchievementRarity.bronze,
  ),
  dedicated(
    'legacy_dedicated',
    'mDedicated',
    LegacyMetric.days,
    30,
    AchievementRarity.silver,
  ),
  unrelenting(
    'legacy_unrelenting',
    'mUnrelenting',
    LegacyMetric.days,
    90,
    AchievementRarity.gold,
  ),
  eternalLoyalty(
    'legacy_eternal_loyalty',
    'mEternal Loyalty',
    LegacyMetric.days,
    365,
    AchievementRarity.platinum,
  ),
  dailyDevotee(
    'legacy_daily_devotee',
    'mDaily Devotee',
    LegacyMetric.daily,
    30,
    AchievementRarity.bronze,
  ),
  dailyVeteran(
    'legacy_daily_veteran',
    'mDaily Veteran',
    LegacyMetric.daily,
    100,
    AchievementRarity.silver,
  ),
  dailyMaster(
    'legacy_daily_master',
    'mDaily Master',
    LegacyMetric.daily,
    200,
    AchievementRarity.gold,
  ),
  dailySovereign(
    'legacy_daily_sovereign',
    'mDaily Sovereign',
    LegacyMetric.daily,
    365,
    AchievementRarity.platinum,
  ),
  relicCollector(
    'legacy_relic_collector',
    'mRelic Collector',
    LegacyMetric.pairs,
    10000,
    AchievementRarity.silver,
  ),
  relicGuardian(
    'legacy_relic_guardian',
    'mRelic Guardian',
    LegacyMetric.pairs,
    50000,
    AchievementRarity.silver,
  ),
  relicSovereign(
    'legacy_relic_sovereign',
    'mRelic Sovereign',
    LegacyMetric.pairs,
    100000,
    AchievementRarity.gold,
  );

  const Legacy(this.id, this.label, this.metric, this.target, this.rarity);
  @override
  final String id, label;
  @override
  final AchievementRarity rarity;
  final LegacyMetric metric;
  final int target;
  @override
  bool get hidden => false;
  @override
  bool unlocked(Set<String> ids) => ids.contains(id);
  @override
  String get description => switch (metric) {
    LegacyMetric.level => 'Clear campaign Level $target',
    LegacyMetric.perfect =>
      'Clear $target different campaign boards without assistance, boosters, mismatches or automatic Vault Heat matches',
    LegacyMetric.boss => 'Defeat $target different campaign bosses',
    LegacyMetric.days =>
      'Play on $target consecutive UTC days. Sync a new campaign clear or verify a Daily Vault each day.',
    LegacyMetric.daily =>
      'Complete $target verified Daily Vaults on different dates',
    LegacyMetric.pairs => 'Match $target pairs on first campaign clears',
  };
}

const allBadges = <VaultBadge>[...Achievement.values, ...Legacy.values];
