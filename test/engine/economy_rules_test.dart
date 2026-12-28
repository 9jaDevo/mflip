import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/engine/scoring/economy_rules.dart';

LevelConfig level(int id) => LevelConfig(
  levelId: id,
  chapter: 1,
  rows: 2,
  cols: 3,
  moves: 10,
  timerSec: 45,
);

void main() {
  test(
    'tutorial is once per install, paid steps cap and reset, duplicates never debit',
    () {
      final progress = SessionProgress();
      expect(progress.coins, 500);
      expect(progress.flashPrice(1, 0), 100);
      expect(progress.flashPrice(3, 0), 0);
      expect(progress.spendFlash(3, 0, 'tutorial'), isTrue);
      expect(progress.spendFlash(3, 0, 'tutorial'), isFalse);
      expect(progress.coins, 500);
      expect(List.generate(6, EconomyRules.flashCost), [
        100,
        150,
        200,
        200,
        200,
        200,
      ]);
      expect(progress.spendFlash(3, 0, 'attempt:0'), isTrue);
      expect(progress.spendFlash(3, 1, 'attempt:1'), isTrue);
      expect(progress.spendFlash(3, 2, 'attempt:2'), isTrue);
      expect(progress.spendFlash(3, 3, 'attempt:3'), isFalse);
      expect(progress.coins, 50);
      expect(progress.flashPrice(3, 0), 100);
    },
  );

  test(
    'golden coins, replay reward and double bonus cannot be repeatedly settled',
    () {
      final progress = SessionProgress();
      expect(
        progress.awardGolden(GoldenPairAwarded(), runId: 'run1', levelId: 7),
        75,
      );
      expect(
        progress.awardGolden(GoldenPairAwarded(), runId: 'run2', levelId: 7),
        0,
      );
      int complete(int stars, String id) =>
          progress.complete(level(1), LevelWon(stars, 1000, 0), runId: id);
      expect(complete(1, 'first'), 50);
      expect(complete(1, 'replay'), 10);
      expect(complete(1, 'another-replay'), 0);
      expect(complete(2, 'upgrade'), 25);
      expect(complete(3, 'final-upgrade'), 25);
      expect(complete(3, 'gold-replay'), 0);
      expect(progress.settleDoubleClear('first', 50), isTrue);
      expect(progress.settleDoubleClear('first', 50), isFalse);
      expect(progress.settleDoubleClear('replay', 10), isFalse);
    },
  );

  test(
    'continued loss survives restart and adds moves and ranked time only once',
    () {
      final config = level(1);
      final engine = GameStateMachine(
        config,
        seed: 21,
        runId: 'continue-attempt',
      );
      engine.onPeekComplete(
        engine.start().whereType<InitialPeekStarted>().single.cue,
      );
      engine.advanceTime(const Duration(seconds: 45));
      engine.showSummary();
      final resumed = GameStateMachine.restore(config, engine.checkpoint()!);
      expect(resumed.resume().single, isA<LevelLost>());
      expect(resumed.continueAfterLoss(), isTrue);
      expect(resumed.movesRemaining, 15);
      expect(resumed.timeRemaining, const Duration(seconds: 15));
      expect(resumed.elapsedTime, const Duration(seconds: 45));
      final recovered = GameStateMachine.restore(config, resumed.checkpoint()!);
      expect(recovered.continueAfterLoss(), isFalse);
      recovered.advanceTime(const Duration(seconds: 15));
      expect(recovered.canContinue, isFalse);
    },
  );
}
