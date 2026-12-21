import '../models/game_events.dart';
import '../models/level_config.dart';
import '../scoring/score_calculator.dart';

enum ChestState { locked, ready, claimed }

enum Booster { flash, bossShield, wildcard }

typedef ChestReward = ({int coins, Booster booster, Duration unlimitedKeys});

/// Ephemeral player inventory and campaign record. No clock or storage access.
final class SessionProgress {
  final _stars = <int, int>{};
  final _claims = <int>{};
  final _boosters = <Booster, int>{};
  int _coins = 500;
  int get coins => _coins;
  int boosterCount(Booster type) => _boosters[type] ?? 0;
  DateTime? _keysUntil;
  DateTime? get unlimitedKeysUntilUtc => _keysUntil;
  int stars(int level) => _stars[level] ?? 0;
  int get current => (_stars.length + 1).clamp(1, 20);
  bool unlocked(int level) => level >= 1 && level <= current;

  // Weak keys guard replay of the same event without retaining old runs.
  final _settled = Expando<bool>();
  void awardGolden(GoldenPairAwarded reward) {
    if (_settled[reward] == true) return;
    _settled[reward] = true;
    _coins += reward.coins;
  }

  int complete(LevelConfig level, LevelWon win) {
    final id = level.levelId;
    if (!unlocked(id)) throw StateError('Level locked');
    final previous = stars(id);
    final award = previous == 0
        ? (level.isBoss ? 250 : win.coins)
        : win.stars > previous
        ? win.coins - ScoreCalculator.coinsForStars(previous)
        : previous == 3
        ? 0
        : 10;
    if (win.stars > previous) _stars[id] = win.stars;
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
    _claims.add(level);
    _coins += loot.coins;
    _boosters[loot.booster] = boosterCount(loot.booster) + 1;
    final until = _keysUntil;
    _keysUntil = (until != null && until.isAfter(now) ? until : now.toUtc())
        .add(loot.unlimitedKeys);
    return loot;
  }
}
