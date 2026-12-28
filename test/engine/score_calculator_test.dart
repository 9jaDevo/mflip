import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/scoring/score_calculator.dart';

void main() {
  test('pair scoring reaches 3.5x at combo six and stays capped', () {
    expect(
      [for (var i = 1; i <= 8; i++) ScoreCalculator.pairPoints(i)],
      [100, 150, 200, 250, 300, 350, 350, 350],
    );
  });

  test('win bonuses count moves and whole seconds only', () {
    expect(
      ScoreCalculator.winBonus(2, const Duration(milliseconds: 3999)),
      180,
    );
    expect(ScoreCalculator.winBonus(2, null), 150);
  });

  test('exact star thresholds include combo and award the correct coins', () {
    int stars(int moves, int maxCombo) => ScoreCalculator.starsForClear(
      movesRemaining: moves,
      startingMoves: 20,
      maxCombo: maxCombo,
    );
    expect(
      [
        stars(0, 8),
        stars(3, 8),
        stars(4, 8),
        stars(6, 8),
        stars(7, 2),
        stars(7, 3),
      ],
      [1, 1, 2, 2, 2, 3],
    );
    expect(
      [for (var n = 1; n <= 3; n++) ScoreCalculator.coinsForStars(n)],
      [50, 75, 100],
    );
  });
}
