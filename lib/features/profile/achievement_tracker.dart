import '../../data/local/save_session.dart';
import '../../engine/fsm/game_state_machine.dart';
import '../../engine/models/game_events.dart';
import 'achievements.dart';

/// Counters and unlocks are captured by the existing atomic save.
class AchievementTracker {
  AchievementTracker(this.save);
  final SaveSession save;
  void Function(Achievement)? onUnlock;
  void Function(Legacy)? onLegacy;
  void evaluateLegacy({bool announce = false}) {
    for (final item in legacyProgress) {
      if (item.current >= item.target &&
          save.progress.unlockAchievement(item.achievement.id) &&
          announce) {
        onLegacy?.call(item.achievement as Legacy);
      }
    }
  }

  Iterable<AchievementProgress> get legacyProgress sync* {
    final p = save.progress;
    final stats = p.legacyStats;
    final ids = p.achievements;
    final perfect = p.perfectLevels.length;
    for (final a in Legacy.values) {
      final earned = a.unlocked(ids);
      final value = switch (a.metric) {
        LegacyMetric.level =>
          p.stars(a.target) > 0
              ? a.target
              : p.clearedCount.clamp(0, a.target - 1),
        LegacyMetric.perfect => perfect,
        LegacyMetric.boss => p.legacyBosses,
        LegacyMetric.days => stats['days'] ?? 0,
        LegacyMetric.daily => stats['daily'] ?? 0,
        LegacyMetric.pairs => p.legacyPairs,
      };
      final day = stats['${a.metric.name}${a.target}'];
      yield AchievementProgress(
        a,
        unlocked: earned,
        current: earned ? a.target : value.clamp(0, a.target),
        target: a.target,
        earnedDate: earned && day != null && day <= 100000
            ? DateTime.utc(1970, 1, 1).add(Duration(days: day))
            : null,
      );
    }
  }

  Map<String, Object?> get _data =>
      (save.transactions['achievementEvidence'] as Map<String, Object?>?) ??
      const {};
  int _count(String key) => _data[key] as int? ?? 0;
  void _store(String key, int value) {
    save.transactions['achievementEvidence'] = {..._data, key: value};
  }

  void _add(String key, int delta) {
    if (delta > 0) _store(key, _count(key) + delta);
  }

  void _max(String key, int n) {
    if (n > _count(key)) _store(key, n);
  }

  void game(GameStateMachine run, GameEvent event, int coins) {
    if (event is LevelWon && run.level.isCampaign && !run.practice) {
      if (run.ranked &&
          !run.assisted &&
          run.completeEvidence &&
          run.misses == 0 &&
          run.boosterUses == 0 &&
          !run.receivedHeatPair) {
        save.progress.recordPerfect(run.level.levelId);
      }
      evaluateLegacy(announce: true);
    }
    _add('coins', coins);
    if (!run.ranked) {
      evaluate();
      return;
    }
    switch (event) {
      case PairMatched(:final comboStreak):
        _add('pairs', 1);
        _max('combo', comboStreak);
      case ChainsReleased(:final count):
        _add('chains', count);
      case FrostCracked():
        _add('frost', 1);
      case FlashPeekStarted():
        _max('flash', 1);
      case BossSwapExecuted():
        if (run.completeEvidence &&
            run.bossSwaps >= 3 &&
            run.flashUses == 0 &&
            !run.usedShield) {
          _max('unshakable', 1);
        }
      case LevelWon():
        if (run.completeEvidence) {
          if (run.level.levelId == 10 && run.boosterUses == 0) {
            _max('sentinel', 1);
          }
          if ([20, 24].contains(run.board.slots.length) &&
              run.board.rows * run.board.cols == run.board.slots.length &&
              run.misses == 0) {
            _max('flawless', 1);
          }
        }
        if (run.ranked && run.timeRemaining?.inSeconds == 1) _max('clutch', 1);
      default:
        break;
    }
    evaluate();
  }

  void campaignReward(int coins) {
    _add('coins', coins);
    evaluate();
  }

  void confirmedActivity({
    int login = 0,
    int earned = 0,
    int? placement,
    bool promoted = false,
  }) {
    _max('login', login);
    _max('verifiedCoins', earned);
    if (placement != null && placement >= 1 && placement <= 10) _max('top', 1);
    if (promoted) _max('promotion', 1);
    evaluate();
  }

  // Call only after the share adapter confirms a branded share.
  void brandedShareCompleted() {
    _max('share', 1);
    evaluate();
  }

  // Call only for a verified completion from the Weekend Boss Rush service.
  void weekendRushCleared() {
    _max('rush', 1);
    evaluate();
  }

  Iterable<AchievementProgress> get progress sync* {
    final p = save.progress;
    final threeStars = p.perfectEvidence;
    for (final item in Achievement.values) {
      final unlocked = item.unlocked(p.achievements);
      final (current, target) = switch (item) {
        Achievement.warmup => (_count('pairs'), 25),
        Achievement.tripleChain => (_count('combo'), 5),
        Achievement.chainLegend => (_count('combo'), 6),
        Achievement.dailyReturn => (_count('login'), 2),
        Achievement.weekWarrior => (_count('login'), 7),
        Achievement.streakKeeper => (p.winStreakCount, 3),
        Achievement.chainBreaker => (_count('chains'), 10),
        Achievement.frostbite => (_count('frost'), 15),
        Achievement.goldenTouch => (threeStars.length, 3),
        Achievement.chapterPerfection => (
          threeStars.where((id) => id <= 10).length,
          10,
        ),
        Achievement.flipChampion => (
          threeStars.where((id) => id <= 20).length,
          20,
        ),
        Achievement.relicHoarder => (
          _count('coins') + _count('verifiedCoins'),
          5000,
        ),
        Achievement.vaultTycoon => (
          _count('coins') + _count('verifiedCoins'),
          25000,
        ),
        _ => (0, 1),
      };
      yield AchievementProgress(
        item,
        unlocked: unlocked,
        current: unlocked ? target : current.clamp(0, target),
        target: target,
      );
    }
  }

  void evaluate() {
    final p = save.progress;
    final levels = List.generate(20, (i) => i + 1);
    final evidence = AchievementEvidence(
      clears: {...levels.where((id) => p.stars(id) > 0)},
      perfect: p.perfectEvidence,
      pairs: _count('pairs'),
      chains: _count('chains'),
      frost: _count('frost'),
      combo: _count('combo'),
      heat: p.winStreakCount,
      login: _count('login'),
      earned: _count('coins') + _count('verifiedCoins'),
      placement: _count('top') > 0 ? 10 : null,
      flash: _count('flash') > 0,
      chest: p.claimedChests.isNotEmpty,
      shared: _count('share') > 0,
      promoted: _count('promotion') > 0,
      rush: _count('rush') > 0,
      sentinelWithoutBoosters: _count('sentinel') > 0,
      flawless: _count('flawless') > 0,
      clutch: _count('clutch') > 0,
      unshakable: _count('unshakable') > 0,
    );
    for (final item in evidence.qualified) {
      if (p.unlockAchievement(item.id)) onUnlock?.call(item);
    }
  }
}
