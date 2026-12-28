import 'dart:math' as math;

abstract final class ScoreCalculator {
  static int pairPoints(int comboStreak) {
    if (comboStreak < 1) throw ArgumentError.value(comboStreak, 'comboStreak');
    return 100 + 50 * math.min(comboStreak - 1, 5);
  }

  static int winBonus(int movesRemaining, Duration? timeRemaining) =>
      movesRemaining * 75 + (timeRemaining?.inSeconds ?? 0) * 10;

  /// Call after a board clear. Integer arithmetic includes both exact thresholds.
  static int starsForClear({
    required int movesRemaining,
    required int startingMoves,
    required int maxCombo,
    int requiredCombo = 3,
  }) {
    if (movesRemaining * 100 >= startingMoves * 35 &&
        maxCombo >= requiredCombo) {
      return 3;
    }
    if (movesRemaining * 100 >= startingMoves * 20) return 2;
    return 1;
  }

  static int coinsForStars(int stars) => switch (stars) {
    1 => 50,
    2 => 75,
    3 => 100,
    _ => throw ArgumentError.value(stars, 'stars'),
  };
}
