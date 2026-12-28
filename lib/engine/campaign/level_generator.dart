import '../boss/boss_definition.dart';
import '../models/board_model.dart';
import '../models/level_config.dart';
import '../models/seeded_random.dart';
import '../models/vault_slot.dart';

enum Difficulty { easy, moderate, challenging, guardian }

/// Immutable campaign v2. Keep the Node mirror and cross-runtime vectors in sync.
final class LevelGenerator {
  final _cache = <int, LevelConfig>{};
  int get cached => _cache.length;

  static const _intro = [
    (6, 12, 90),
    (6, 11, 85),
    (8, 14, 100),
    (8, 13, 95),
    (8, 16, 120),
    (8, 16, 115),
    (8, 15, 110),
    (8, 16, 115),
    (8, 16, 120),
    (8, 18, 130),
    (10, 20, 135),
    (8, 15, 100),
    (10, 17, 115),
    (8, 15, 110),
    (12, 21, 140),
    (8, 16, 115),
    (10, 18, 115),
    (10, 16, 105),
    (8, 16, 120),
    (12, 23, 150),
  ];
  static const bands = [
    (10, 6, 8, 8, 8),
    (20, 8, 10, 12, 12),
    (50, 8, 10, 12, 14),
    (75, 10, 12, 14, 16),
    (100, 12, 14, 16, 18),
    (150, 14, 16, 18, 20),
    (250, 16, 20, 20, 24),
    (LevelConfig.maxId, 8, 24, 20, 24),
  ];
  static (int, int) bounds(int id) {
    final band = bands.firstWhere((b) => id <= b.$1);
    return id % 5 == 0 ? (band.$4, band.$5) : (band.$2, band.$3);
  }

  static int campaignPairs(int id) {
    final seed = id == 1 ? 41 : SeededRandom(id + 1000003).nextInt(2147483646);
    return _slots(id, SeededRandom(seed + 2077), 0) ~/ 2;
  }

  static int _slots(int id, SeededRandom random, int bias) {
    final (low, high) = bounds(id);
    final intro = id <= 20 ? _intro[id - 1] : null;
    final slots =
        ((intro?.$1 ??
                    (id % 5 == 1
                        ? low
                        : id == 105
                        ? 20
                        : low + 2 * random.nextInt(1 + (high - low) ~/ 2))) +
                2 * bias)
            .clamp(low, high);

    return slots;
  }

  static Difficulty difficulty(int id) => switch (id % 10) {
    0 => Difficulty.guardian,
    5 => Difficulty.challenging,
    3 || 7 => Difficulty.moderate,
    8 => id % 20 == 8 ? Difficulty.challenging : Difficulty.moderate,
    _ => Difficulty.easy,
  };
  LevelConfig resolve(int id) {
    final hit = _cache.remove(id);
    final config = hit ?? generate(id);
    if (_cache.length >= 32) _cache.remove(_cache.keys.first);
    return _cache[id] = config;
  }

  LevelConfig generate(
    int id, {
    int? practiceBias,
    bool Function(LevelConfig)? accept,
  }) {
    RangeError.checkValueInInterval(id, 1, LevelConfig.maxId);
    final seed = id == 1 ? 41 : SeededRandom(id + 1000003).nextInt(2147483646);
    final random = SeededRandom(seed + 2077);

    final intro = id <= 20 ? _intro[id - 1] : null;
    final wave = difficulty(id);
    final easy = wave == Difficulty.easy;
    final boss = id % 5 == 0 ? BossDefinition.values[(id ~/ 5 - 1) % 4] : null;
    final bias = (practiceBias ?? 0).clamp(-1, 1);
    final slots = _slots(id, random, bias);
    final cols = slots == 6
        ? 3
        : slots <= 16
        ? 4
        : slots <= 20
        ? 5
        : 6;
    final pairs = slots ~/ 2;
    final moves =
        (intro?.$2 ??
            (pairs * 2 +
                (easy
                    ? 6
                    : boss != null
                    ? 4
                    : wave == Difficulty.moderate
                    ? 3
                    : 1))) -
        bias * 2;
    final timer =
        (intro?.$3 ??
            (pairs * 9 +
                (easy
                    ? 65
                    : boss != null
                    ? 55
                    : 40))) -
        bias * 10;
    final peek =
        (id <= 3
            ? 5.0
            : id <= 10
            ? 4.0
            : easy
            ? 3.5
            : 2.5) -
        bias * .5;
    LevelConfig build(Map<int, SlotModifier> mods, bool tremor) => LevelConfig(
      rules: 2,
      levelId: id,
      chapter: (id - 1) ~/ 10 + 1,
      rows: (slots + cols - 1) ~/ cols,
      cols: cols,
      activeSlots: slots,
      canonicalSeed: seed,
      moves: moves,
      timerSec: timer,
      peekSec: peek,
      mode: practiceBias == null ? RunMode.campaign : RunMode.practice,
      modifiers: mods,
      tremor: tremor,
      boss: boss == null
          ? null
          : BossConfig(
              id: boss.id,
              name: boss.title,
              swapSlots: boss.maxTargets,
              swapEveryMoves: id == 5 ? 3 : boss.interval,
              telegraphMs: 1500,
            ),
    );
    for (var attempt = 0; attempt < 8; attempt++) {
      final mods = <int, SlotModifier>{};
      final mechanic = id <= 10
          ? id
          : id <= 20
          ? const {12: 6, 13: 8, 14: 9, 17: 6, 18: 8, 19: 9}[id]
          : boss != null || id % 5 == 1 || bias < 0
          ? null
          : 6 + random.nextInt(4);
      final tremor = mechanic == 9 && pairs.isEven;
      if (mechanic == 6) {
        mods[1] = SlotModifier.chained;
        if (slots >= 8 && slots != 10) mods[cols + 2] = SlotModifier.chained;
      } else if (mechanic == 7) {
        mods[0] = mods[slots - 1] = SlotModifier.golden;
      } else if (mechanic == 8 || (mechanic == 9 && !tremor)) {
        mods[random.nextInt(pairs)] = mods[pairs + random.nextInt(pairs)] =
            SlotModifier.frost;
      }
      if (id > 50 && mechanic == 6 && !easy && bias >= 0) {
        mods[slots - 1] = SlotModifier.frost;
      }
      final candidate = build(mods, tremor);
      try {
        final board = BoardModel.seeded(
          rows: candidate.rows,
          cols: cols,
          activeSlots: slots,
          seed: seed,
          modifiers: mods,
        );
        if (board.totalPairs != pairs ||
            moves * 65 < pairs * 100 ||
            timer < 30 ||
            accept?.call(candidate) == false) {
          continue;
        }
        return candidate;
      } on ArgumentError {
        continue;
      }
    }
    return build(const {}, false);
  }
}
