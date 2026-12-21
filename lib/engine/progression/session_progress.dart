import '../models/game_events.dart';
import '../models/level_config.dart';
import '../scoring/economy_rules.dart';

enum ChestState { locked, ready, claimed }

enum Booster { flash, bossShield, wildcard }

typedef ChestReward = ({int coins, Booster booster, Duration unlimitedKeys});

typedef LevelRecord = ({
  int stars,
  int bestScore,
  int? bestTimeMicros,
  bool ranked,
});

/// Mutable campaign state. Persistence captures detached copies of its values.
final class SessionProgress {
  final _ranked = <int, LevelRecord>{};
  final _assist = <int, LevelRecord>{};
  final _rewardIds = <String>{};
  final _achievements = <String>{};
  int _highest = 1;
  int vaultKeys = 5;
  int winStreakCount = 0;
  Map<int, LevelRecord> get ranked => Map.unmodifiable(_ranked);
  Map<int, LevelRecord> get unranked => Map.unmodifiable(_assist);
  Set<int> get claimedChests => Set.unmodifiable(_claims);
  Set<String> get achievements => Set.unmodifiable(_achievements);
  Set<String> get settledRewards => Set.unmodifiable(_rewardIds);

  void restoreLocal({
    required int coins,
    required int keys,
    required int streak,
    required Map<Booster, int> boosters,
    required DateTime? keysUntil,
    required Set<String> rewardIds,
  }) {
    _coins = coins;
    vaultKeys = keys;
    winStreakCount = streak;
    _boosters
      ..clear()
      ..addAll(boosters);
    _keysUntil = keysUntil;
    _rewardIds
      ..clear()
      ..addAll(rewardIds);
  }

  void mergeCampaign({
    required int highest,
    required Map<int, LevelRecord> ranked,
    required Map<int, LevelRecord> unranked,
    required Set<int> claims,
    required Set<String> achievements,
  }) {
    if (highest > _highest) _highest = highest;
    for (final entry in ranked.entries) {
      _ranked[entry.key] = best(_ranked[entry.key], entry.value);
    }
    for (final entry in unranked.entries) {
      _assist[entry.key] = best(_assist[entry.key], entry.value);
    }
    _claims.addAll(claims);
    _achievements.addAll(achievements);
  }

  static LevelRecord best(LevelRecord? earlier, LevelRecord candidate) {
    if (earlier == null) return candidate;
    final a = earlier.bestTimeMicros, b = candidate.bestTimeMicros;
    return (
      stars: earlier.stars > candidate.stars ? earlier.stars : candidate.stars,
      bestScore: earlier.bestScore > candidate.bestScore
          ? earlier.bestScore
          : candidate.bestScore,
      bestTimeMicros: a == null
          ? b
          : b == null || a < b
          ? a
          : b,
      ranked: candidate.ranked,
    );
  }

  final _claims = <int>{};
  final _boosters = <Booster, int>{};
  int _coins = EconomyRules.startingCoins;
  int get coins => _coins;
  int boosterCount(Booster type) => _boosters[type] ?? 0;
  DateTime? _keysUntil;
  DateTime? get unlimitedKeysUntilUtc => _keysUntil;
  int stars(int level) {
    final ranked = _ranked[level]?.stars ?? 0,
        assist = _assist[level]?.stars ?? 0;
    return ranked > assist ? ranked : assist;
  }

  int get current => _highest;
  bool unlocked(int level) => level >= 1 && level <= current;

  // Weak keys guard replay of the same event without retaining old runs.
  final _settled = Expando<bool>();
  int awardGolden(GoldenPairAwarded reward, {String? runId, int? levelId}) {
    if (_settled[reward] == true) return 0;
    if (levelId != null) {
      final alreadyPaid = _rewardIds.any((key) => key.startsWith('golden:'));
      if (alreadyPaid || !_rewardIds.add('golden-level:$levelId')) return 0;
      if (runId != null) _rewardIds.add('golden-award:$runId');
    } else if (runId != null && !_rewardIds.add('golden:$runId')) {
      return 0;
    }
    _settled[reward] = true;
    _coins += reward.coins;
    return reward.coins;
  }

  int flashPrice(int level, int pricedUses) =>
      level == 3 && !_rewardIds.contains('tutorial:flash:3')
      ? 0
      : EconomyRules.flashCost(pricedUses);

  bool spendFlash(int level, int pricedUses, String useId) {
    final key = 'flash:$useId';
    if (_rewardIds.contains(key)) return false;
    final price = flashPrice(level, pricedUses);
    if (_coins < price) return false;
    _rewardIds.add(key);
    if (price == 0) _rewardIds.add('tutorial:flash:3');
    _coins -= price;
    return true;
  }

  bool settleDoubleClear(String attempt, int originalCoins) {
    if (![50, 75, 100].contains(originalCoins) ||
        !_rewardIds.add('double:$attempt')) {
      return false;
    }
    _coins += originalCoins;
    return true;
  }

  int complete(
    LevelConfig level,
    LevelWon win, {
    String? runId,
    bool ranked = true,
    Duration? elapsed,
  }) {
    final id = level.levelId;
    if (!unlocked(id)) throw StateError('Level locked');
    if (runId != null && !_rewardIds.add('clear:$runId')) return 0;
    final previous = stars(id);
    final replayKey = 'replay:$id';
    final award = EconomyRules.clearCoins(
      previousStars: previous,
      stars: win.stars,
      boss: level.isBoss,
      replayBonusUsed: _rewardIds.contains(replayKey),
    );
    if (award == 10) _rewardIds.add(replayKey);
    final records = ranked ? _ranked : _assist;
    records[id] = best(records[id], (
      stars: win.stars,
      bestScore: win.score,
      bestTimeMicros: ranked ? elapsed?.inMicroseconds : null,
      ranked: ranked,
    ));
    if (id == current && id < 20) _highest++;
    winStreakCount++;
    _coins += award;
    return award;
  }

  static const milestones = <int, ChestReward>{
    3: (
      coins: 150,
      booster: Booster.flash,
      unlimitedKeys: Duration(minutes: 15),
    ),
    7: (
      coins: 250,
      booster: Booster.bossShield,
      unlimitedKeys: Duration(minutes: 20),
    ),
    10: (
      coins: 400,
      booster: Booster.wildcard,
      unlimitedKeys: Duration(minutes: 30),
    ),
  };
  static ChestReward? reward(int level) =>
      level < 1 || level > 20 ? null : milestones[(level - 1) % 10 + 1];

  ChestState chest(int level) => _claims.contains(level)
      ? ChestState.claimed
      : stars(level) > 0 && reward(level) != null
      ? ChestState.ready
      : ChestState.locked;

  ChestReward? claim(int level, DateTime now) {
    if (chest(level) != ChestState.ready) return null;
    final loot = reward(level)!;
    if (!_rewardIds.add('chest:$level')) return null;
    _claims.add(level);
    _coins += loot.coins;
    _boosters[loot.booster] = boosterCount(loot.booster) + 1;
    final until = _keysUntil;
    _keysUntil = (until != null && until.isAfter(now) ? until : now.toUtc())
        .add(loot.unlimitedKeys);
    return loot;
  }
}
