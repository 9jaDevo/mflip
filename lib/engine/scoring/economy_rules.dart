import 'score_calculator.dart';

abstract final class EconomyRules {
  static const startingCoins = 500;
  static const continueMoves = 5;
  static const continueSeconds = 15;

  static int flashCost(int pricedUses) => switch (pricedUses) {
    0 => 100,
    1 => 150,
    _ => 200,
  };

  static int endlessCoins(int id, int previous, int stars) {
    if (stars <= previous) return 0;
    if (id % 5 == 0) return previous == 0 ? 50 : 0;
    const values = [0, 10, 15, 20];
    return values[stars] - values[previous];
  }

  static int clearCoins({
    required int previousStars,
    required int stars,
    required bool boss,
    required bool replayBonusUsed,
  }) {
    if (previousStars == 0) {
      return boss ? 250 : ScoreCalculator.coinsForStars(stars);
    }
    if (stars > previousStars) {
      return ScoreCalculator.coinsForStars(stars) -
          ScoreCalculator.coinsForStars(previousStars);
    }
    return previousStars == 3 || replayBonusUsed ? 0 : 10;
  }
}
