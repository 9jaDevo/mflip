import '../campaign/level_generator.dart';
import '../models/game_events.dart';
import '../models/level_config.dart';
import '../retention/retention_rules.dart';
import '../scoring/economy_rules.dart';

export '../retention/retention_rules.dart' show Booster;

enum ChestState { locked, ready, claimed }

typedef ChestReward = ({int coins, Booster? booster, Duration unlimitedKeys});

typedef LevelRecord = ({
  int stars,
  int bestScore,
  int? bestTimeMicros,
  bool ranked,
});

/// Mutable campaign state. Persistence captures detached copies of its values.
final class SessionProgress {
  // Receipt and badge sets only grow outside restore and breakHeat.
  // Equal-size record upgrades and removals also invalidate frozen history.
  int _revision = 0;
  (int, int, int) get historyStamp =>
      (_revision, _rewardIds.length, _achievements.length);
  final _v2 = <int, LevelRecord>{}, _v2Assist = <int, LevelRecord>{};
  Map<int, LevelRecord> get standardV2 => Map.unmodifiable(_v2);
  Map<int, LevelRecord> get assistedV2 => Map.unmodifiable(_v2Assist);
  int comparableScore(LevelConfig level) =>
      (level.rules == 2 ? _v2 : _ranked)[level.levelId]?.bestScore ?? 0;
  int qualifiedStars(int id) =>
      _max(_ranked[id]?.stars ?? 0, _v2[id]?.stars ?? 0);
  // The only open-ended perfect-clear threshold is Golden Touch.
  // Retain the first twenty individually and stop after three later examples.
  final _laterThreeStars = <int>{};
  Set<int> get perfectEvidence => {
    for (var id = 1; id <= 20; id++)
      if (qualifiedStars(id) == 3) id,
    ..._laterThreeStars,
  };
  static int _max(int a, int b) => a > b ? a : b;
  Set<int> get completed => {
    ..._ranked.keys,
    ..._assist.keys,
    ..._v2.keys,
    ..._v2Assist.keys,
  };
  (int, int, int) get campaignStamp =>
      (_revision, _claims.length, _achievements.length);
  int _legacyPairs = 0, _legacyBosses = 0;
  int get legacyPairs => _legacyPairs;
  int get legacyBosses => _legacyBosses;
  final _perfectLevels = <int>{};
  Set<int> get perfectLevels => Set.unmodifiable(_perfectLevels);
  final _legacyStats = <String, int>{};
  Map<String, int> get legacyStats => Map.unmodifiable(_legacyStats);
  int? _recentClear;
  int? get recentClear => _recentClear;
  void recordPerfect(int id) {
    if (_perfectLevels.length < 100 &&
        qualifiedStars(id) > 0 &&
        _perfectLevels.add(id)) {
      _revision++;
    }
  }

  void mergeLegacyStats(Map<String, int> stats) {
    for (final entry in stats.entries) {
      if (entry.value > (_legacyStats[entry.key] ?? 0)) {
        _legacyStats[entry.key] = entry.value;
        _revision++;
      }
    }
  }

  // Historical v1 boards take precedence over later v2 replays.
  static const _originalPairs = [
    3,
    4,
    6,
    8,
    8,
    10,
    10,
    10,
    10,
    12,
    12,
    12,
    12,
    12,
    12,
    12,
    12,
    12,
    12,
    12,
  ];
  int _pairCount(int id) => _ranked.containsKey(id) || _assist.containsKey(id)
      ? _originalPairs[id - 1]
      : LevelGenerator.campaignPairs(id);
  int _stars = 0, _cleared = 0;
  void _countChange(int id, int previous) {
    final now = stars(id);
    if (id > 20 && _laterThreeStars.length < 3 && qualifiedStars(id) == 3) {
      _laterThreeStars.add(id);
    }
    _stars += now - previous;
    if (previous == 0 && now > 0) {
      _cleared++;
      _legacyPairs += _pairCount(id);
      if (id % 5 == 0) _legacyBosses++;
    }
  }

  int get lifetimeStars => _stars;
  int get clearedCount => _cleared;

  int get currentChapter => (_highest - 1) ~/ 10 + 1;
  final _ranked = <int, LevelRecord>{};
  final _assist = <int, LevelRecord>{};
  final _rewardIds = <String>{};
  // A single bounded change set belongs to the current immutable save base.
  final _changedReceipts = <String>{};
  final _changedLevels = <int>{};
  bool _needsBase = true;
  bool get needsHistoryBase => _needsBase;
  void beginHistoryBase({
    Iterable<int> levels = const [],
    Iterable<String> receipts = const [],
  }) {
    _changedReceipts.clear();
    _changedLevels.clear();
    _needsBase = false;
    for (final id in levels) {
      _track(_changedLevels, id);
    }
    for (final key in receipts) {
      _track(_changedReceipts, key);
    }
  }

  void _track<T>(Set<T> keys, T key) {
    if (_needsBase) return;
    keys.add(key);
    if (keys.length > 256) _needsBase = true;
  }

  bool _recordReceipt(String key) {
    if (!_rewardIds.add(key)) return false;
    _track(_changedReceipts, key);
    return true;
  }

  Map<String, bool> get receiptChanges => {
    for (final key in _changedReceipts) key: _rewardIds.contains(key),
  };
  Set<int> get changedLevels => Set.unmodifiable(_changedLevels);
  LevelRecord? recordAt(int id, {required bool modern, required bool ranked}) =>
      (modern ? (ranked ? _v2 : _v2Assist) : (ranked ? _ranked : _assist))[id];
  final _achievements = <String>{};
  int _highest = 1;
  int vaultKeys = 5;
  DateTime? keyRegenSince;
  int keyCapacity = 5;

  void regenerateKeys(DateTime now, int capacity) {
    keyCapacity = capacity;
    final updated = refillElapsedKeys(
      vaultKeys,
      capacity,
      keyRegenSince,
      now.toUtc(),
    );
    vaultKeys = updated.keys;
    keyRegenSince = updated.since;
  }

  bool unlimitedAt(DateTime now) => _keysUntil?.isAfter(now) ?? false;

  void finishEnergy(
    String attempt,
    DateTime now, {
    required bool won,
    bool boss = false,
    bool unlimited = false,
  }) {
    if (attempt.isEmpty || !_recordReceipt('key-result:$attempt')) return;
    if (won) {
      if (boss) {
        vaultKeys = keyCapacity;
        keyRegenSince = null;
      }
    } else {
      winStreakCount = 0;
      if (!unlimited && !unlimitedAt(now) && vaultKeys > 0) {
        vaultKeys--;
        keyRegenSince ??= now.toUtc();
      }
    }
  }

  bool spendBooster(Booster booster, int price) {
    final count = boosterCount(booster);
    if (count > 0 && price != 0) {
      _boosters[booster] = count - 1;
      return true;
    }
    if (_coins < price) return false;
    _coins -= price;
    return true;
  }

  bool refillLocalKeys(int count, DateTime now) {
    if (vaultKeys != 0 || unlimitedAt(now)) return false;
    final price = count == 1 ? 150 : 500;
    if (_coins < price) return false;
    _coins -= price;
    vaultKeys = count == 1 ? 1 : keyCapacity;
    if (vaultKeys == keyCapacity) keyRegenSince = null;
    return true;
  }

  bool grantLocalItem(String id, {Booster? booster, int keys = 0}) {
    if (!_recordReceipt('inventory:$id')) return true;
    if (booster != null) _boosters[booster] = boosterCount(booster) + 1;
    if (keys > 0) {
      vaultKeys = (vaultKeys + keys).clamp(0, keyCapacity);
      if (vaultKeys == keyCapacity) keyRegenSince = null;
    }
    return true;
  }

  int beginAttempt(int level, String attempt) {
    final first = _recordReceipt('attempt-level:$level');
    if (first && stars(level) == 0) _recordReceipt('first-attempt:$attempt');
    return winStreakCount.clamp(0, 3);
  }

  void breakHeat(String attempt) {
    winStreakCount = 0;
    if (_rewardIds.remove('first-attempt:$attempt')) {
      _track(_changedReceipts, 'first-attempt:$attempt');
      _revision++;
    }
  }

  bool get tutorialStarted => _rewardIds.contains('tutorial:started');

  void markTutorialStarted() => _recordReceipt('tutorial:started');

  int winStreakCount = 0;
  Map<int, LevelRecord> get ranked => Map.unmodifiable(_ranked);
  Map<int, LevelRecord> get unranked => Map.unmodifiable(_assist);
  Set<int> get claimedChests => Set.unmodifiable(_claims);
  bool unlockAchievement(String id) => _achievements.add(id);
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
    _revision++;
    _needsBase = true;
    _rewardIds
      ..clear()
      ..addAll(rewardIds);
  }

  void mergeCampaign({
    Set<int> perfectLevels = const {},
    Map<String, int> legacyStats = const {},
    required int highest,
    Map<int, LevelRecord> standardV2 = const {},
    Map<int, LevelRecord> assistedV2 = const {},
    required Map<int, LevelRecord> ranked,
    required Map<int, LevelRecord> unranked,
    required Set<int> claims,
    required Set<String> achievements,
  }) {
    void combine(Map<int, LevelRecord> dest, Map<int, LevelRecord> incoming) {
      for (final e in incoming.entries) {
        final merged = best(dest[e.key], e.value);
        if (merged != dest[e.key]) {
          final previous = stars(e.key);
          final oldPairs = previous > 0 && e.key <= 20 ? _pairCount(e.key) : 0;
          dest[e.key] = merged;
          if (oldPairs > 0) _legacyPairs += _pairCount(e.key) - oldPairs;
          _countChange(e.key, previous);
          _revision++;
          _track(_changedLevels, e.key);
        }
      }
    }

    combine(_v2, standardV2);
    combine(_v2Assist, assistedV2);
    combine(_ranked, ranked);
    combine(_assist, unranked);
    perfectLevels.forEach(recordPerfect);
    mergeLegacyStats(legacyStats);
    if (highest > _highest) {
      _highest = highest;
      _revision++;
    }
    for (final id in claims) {
      if (_claims.add(id)) _track(_changedLevels, id);
    }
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
    final ranked = qualifiedStars(level), assist = _assist[level]?.stars ?? 0;
    return _max(_max(ranked, assist), _v2Assist[level]?.stars ?? 0);
  }

  int get current => _highest;
  bool unlocked(int level) => level >= 1 && level <= current;

  // Weak keys guard replay of the same event without retaining old runs.
  final _settled = Expando<bool>();
  int awardGolden(GoldenPairAwarded reward, {String? runId, int? levelId}) {
    if ((levelId ?? 0) > 20 || _settled[reward] == true) return 0;
    if (levelId != null) {
      // A recovered clear does not carry the other device's wallet receipts.
      // Never backfill a golden bonus whose original payment cannot be proved.
      if (stars(levelId) > 0) return 0;
      final alreadyPaid = _rewardIds.any((key) => key.startsWith('golden:'));
      if (alreadyPaid || !_recordReceipt('golden-level:$levelId')) return 0;
      if (runId != null) _recordReceipt('golden-award:$runId');
    } else if (runId != null && !_recordReceipt('golden:$runId')) {
      return 0;
    }
    _settled[reward] = true;
    _coins += reward.coins;
    return reward.coins;
  }

  int flashPrice(int level, int pricedUses) =>
      level == 3 && !_rewardIds.contains('tutorial:flash:3')
      ? 0
      : boosterCount(Booster.flash) > 0
      ? 0
      : EconomyRules.flashCost(pricedUses);

  bool spendFlash(int level, int pricedUses, String useId) {
    final key = 'flash:$useId';
    if (_rewardIds.contains(key)) return false;
    final price = flashPrice(level, pricedUses);
    if (_coins < price) return false;
    _recordReceipt(key);
    if (price == 0) {
      if (level == 3 && _recordReceipt('tutorial:flash:3')) return true;
      _boosters[Booster.flash] = boosterCount(Booster.flash) - 1;
    }
    _coins -= price;
    return true;
  }

  bool settleDoubleClear(String attempt, int originalCoins) {
    if (_rewardIds.contains('endless:$attempt') ||
        ![50, 75, 100].contains(originalCoins) ||
        !_recordReceipt('double:$attempt')) {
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
    if (!level.isCampaign) return 0;
    if (!unlocked(id)) throw StateError('Level locked');
    if (runId != null && !_recordReceipt('clear:$runId')) return 0;
    if (id > 20 && runId != null) _recordReceipt('endless:$runId');
    if (level.assistance != Assistance.none) ranked = false;
    final previous = stars(id);
    final replayKey = 'replay:$id';
    final firstKey = 'first-clear:$id';
    final fresh = previous == 0 && _recordReceipt(firstKey);
    if (previous > 0) _recordReceipt(firstKey);
    final award = previous == 0 && !fresh
        ? 0
        : id > 20
        ? EconomyRules.endlessCoins(id, previous, win.stars)
        : EconomyRules.clearCoins(
            previousStars: previous,
            stars: win.stars,
            boss: level.isBoss,
            replayBonusUsed: _rewardIds.contains(replayKey),
          );
    if (id <= 20 && award == 10) _recordReceipt(replayKey);
    final records = level.rules == 2
        ? (ranked ? _v2 : _v2Assist)
        : ranked
        ? _ranked
        : _assist;
    _revision++;
    _track(_changedLevels, id);
    records[id] = best(records[id], (
      stars: win.stars,
      bestScore: win.score,
      bestTimeMicros: ranked ? elapsed?.inMicroseconds : null,
      ranked: ranked,
    ));
    _countChange(id, previous);
    if (previous == 0) _recentClear = id;
    if (id == current && id < LevelConfig.maxId) _highest++;
    if (!ranked) {
      winStreakCount = 0;
    } else if (runId == null || _rewardIds.contains('first-attempt:$runId')) {
      winStreakCount = (winStreakCount + 1).clamp(0, 3);
    }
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
  static ChestReward? reward(int level) {
    if (level < 1 || level > LevelConfig.maxId) return null;
    final position = (level - 1) % 10 + 1;
    if (level <= 20) return milestones[position];
    final coins = const {3: 15, 7: 25, 10: 40}[position];
    return coins == null
        ? null
        : (coins: coins, booster: null, unlimitedKeys: Duration.zero);
  }

  ChestState chest(int level) => _claims.contains(level)
      ? ChestState.claimed
      : stars(level) > 0 && reward(level) != null
      ? ChestState.ready
      : ChestState.locked;

  ChestReward? claim(int level, DateTime now) {
    if (chest(level) != ChestState.ready) return null;
    final loot = reward(level)!;
    if (!_recordReceipt('chest:$level')) return null;
    _claims.add(level);
    _track(_changedLevels, level);
    _coins += loot.coins;
    final booster = loot.booster;
    if (booster == null) return loot;
    _boosters[booster] = boosterCount(booster) + 1;
    final until = _keysUntil;
    _keysUntil = (until != null && until.isAfter(now) ? until : now.toUtc())
        .add(loot.unlimitedKeys);
    return loot;
  }
}
