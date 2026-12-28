import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';

GameStateMachine _game({
  int rows = 2,
  int cols = 3,
  int moves = 10,
  int timerSec = 45,
  bool assist = false,
  BossConfig? boss,
  int? targetScore2Star,
}) => GameStateMachine(
  LevelConfig(
    levelId: 1,
    chapter: 1,
    rows: rows,
    cols: cols,
    moves: moves,
    timerSec: timerSec,
    boss: boss,
    targetScore2Star: targetScore2Star,
  ),
  seed: 41,
  assistMode: assist,
);

AnimationCue _open(GameStateMachine game) {
  final events = game.start();
  final cue = (events.last as InitialPeekStarted).cue;
  game.onPeekComplete(cue);
  return cue;
}

AnimationCue _tap(GameStateMachine game, int slotId) =>
    (game.tapSlot(slotId).single as CardRevealed).cue;

int _partner(GameStateMachine game, int slotId) => game.board.slots
    .firstWhere(
      (slot) =>
          slot.slotId != slotId &&
          slot.relicId == game.board.slots[slotId].relicId,
    )
    .slotId;

int _different(GameStateMachine game, int slotId) => game.board.slots
    .firstWhere(
      (slot) =>
          slot.state == SlotState.faceDown &&
          slot.relicId != game.board.slots[slotId].relicId,
    )
    .slotId;

int _hidden(GameStateMachine game) => game.board.slots
    .firstWhere((slot) => slot.state == SlotState.faceDown)
    .slotId;

List<GameEvent> _pair(GameStateMachine game, int a, int b) {
  game.onFlip1Complete(_tap(game, a));
  return game.onFlip2Complete(_tap(game, b));
}

void _expectLocked(GameStateMachine game) {
  final before = game.board;
  final phase = game.phase;
  final moves = game.movesRemaining;
  expect(game.isInputLocked, isTrue);
  for (final slot in before.slots) {
    expect(game.tapSlot(slot.slotId), isEmpty);
  }
  expect(game.flashPeek(), isEmpty);
  expect(game.board, same(before));
  expect(game.phase, phase);
  expect(game.movesRemaining, moves);
}

void main() {
  test('only the two pick phases unlock input, including the boss turn', () {
    expect(GamePhase.values.where((phase) => !phase.isInputLocked), [
      GamePhase.awaitingFirstPick,
      GamePhase.awaitingSecondPick,
    ]);
    expect(GamePhase.bossTurn.isInputLocked, isTrue);
  });

  test(
    'init and initial peek lock input and peek leaves the board untouched',
    () {
      final game = _game();
      final board = game.board;
      _expectLocked(game);
      game.showSummary();
      expect(game.phase, GamePhase.levelInit);
      final events = game.start();
      expect(events.map((event) => event.runtimeType), [
        LevelInitialized,
        InitialPeekStarted,
      ]);
      final peek = events.last as InitialPeekStarted;
      expect(peek.cue.duration, const Duration(seconds: 3));
      expect(game.start(), isEmpty);
      _expectLocked(game);
      game.advanceTime(const Duration(minutes: 1));
      expect(game.timeRemaining, const Duration(seconds: 45));
      expect(game.onPeekComplete(peek.cue).single, isA<InitialPeekEnded>());
      expect(game.onPeekComplete(peek.cue), isEmpty);
      expect(game.phase, GamePhase.awaitingFirstPick);
      expect(game.board, same(board));
    },
  );

  test('50 rapid taps are ignored during each flip animation', () {
    final game = _game();
    _open(game);
    final first = _tap(game, 0);
    expect(first.duration, const Duration(milliseconds: 180));
    _expectLocked(game);
    for (var i = 0; i < 50; i++) {
      expect(game.tapSlot(i % game.board.slots.length), isEmpty);
    }
    expect(game.movesRemaining, 10);
    game.onFlip1Complete(first);
    expect(game.tapSlot(0), isEmpty);
    expect(game.tapSlot(-1), isEmpty);
    expect(game.tapSlot(100), isEmpty);
    final second = _tap(game, _partner(game, 0));
    _expectLocked(game);
    for (var i = 0; i < 50; i++) {
      expect(game.tapSlot(i % game.board.slots.length), isEmpty);
    }
    expect(game.movesRemaining, 10);
    expect(game.board.pairsMatched, 0);
    expect(game.onFlip2Complete(second).single, isA<PairMatched>());
    expect(game.tapSlot(0), isEmpty);
    expect(game.movesRemaining, 9);
    expect(game.board.pairsMatched, 1);
  });

  test('out-of-order, duplicate and previous-turn callbacks are no-ops', () {
    final game = _game();
    final peek = _open(game);
    final first = _tap(game, 0);
    expect(game.onFlip2Complete(first), isEmpty);
    game.onFlip1Complete(peek);
    expect(game.phase, GamePhase.animatingFlip1);
    game.onFlip1Complete(first);
    final second = _tap(game, _partner(game, 0));
    expect(game.onFlip2Complete(first), isEmpty);
    game.onFlip1Complete(first);
    expect(game.phase, GamePhase.animatingFlip2);
    expect(game.onFlip2Complete(second).single, isA<PairMatched>());
    final next = _hidden(game);
    final nextFirst = _tap(game, next);
    game.onFlip1Complete(first);
    expect(game.phase, GamePhase.animatingFlip1);
    game.onFlip1Complete(nextFirst);
    final nextSecond = _tap(game, _partner(game, next));
    expect(game.onFlip2Complete(second), isEmpty);
    expect(game.phase, GamePhase.animatingFlip2);
    expect(game.onFlip2Complete(nextSecond).single, isA<PairMatched>());
    expect(game.onFlip2Complete(nextSecond), isEmpty);
    expect(game.movesRemaining, 8);
  });

  for (final pick in [
    GamePhase.awaitingFirstPick,
    GamePhase.awaitingSecondPick,
  ]) {
    test('Flash is visual-only and restores ${pick.name}', () {
      final game = _game();
      _open(game);
      _pair(game, 0, _partner(game, 0));
      final slot = _hidden(game);
      if (pick == GamePhase.awaitingSecondPick) {
        game.onFlip1Complete(_tap(game, slot));
      }
      final board = game.board;
      final flash = game.flashPeek().single as FlashPeekStarted;
      expect(flash.durationSec, 2);
      expect(game.phase, GamePhase.flashActive);
      _expectLocked(game);
      expect(game.board, same(board));
      final events = game.onFlashComplete(flash.cue);
      expect(events.map((event) => event.runtimeType), [
        FlashPeekEnded,
        BoardReconcileRequired,
      ]);
      expect((events.last as BoardReconcileRequired).snapshot, same(board));
      expect(game.phase, pick);
      expect(game.board, same(board));
      expect(game.board.pairsMatched, 1);
      expect(game.movesRemaining, 9);
      final next = game.flashPeek().single as FlashPeekStarted;
      expect(game.onFlashComplete(flash.cue), isEmpty);
      game.onFlashComplete(next.cue);
      if (pick == GamePhase.awaitingSecondPick) {
        expect(
          game.onFlip2Complete(_tap(game, _partner(game, slot))).single,
          isA<PairMatched>(),
        );
      }
    });
  }

  test(
    'mismatch holds two reveals, resets combo and preserves earlier matches',
    () {
      final game = _game();
      _open(game);
      _pair(game, 0, _partner(game, 0));
      final a = _hidden(game);
      final b = _different(game, a);
      final mismatch = _pair(game, a, b).single as PairMismatched;
      expect(mismatch.cue.duration, const Duration(milliseconds: 550));
      expect(game.phase, GamePhase.resolvingPair);
      expect(
        game.board.slots.where((slot) => slot.state == SlotState.faceUpTemp),
        hasLength(2),
      );
      _expectLocked(game);
      expect(game.comboStreak, 0);
      expect(game.maxCombo, 1);
      expect(game.score, 100);
      expect(game.movesRemaining, 8);
      expect(
        game.onMismatchHoldComplete(mismatch.cue).single,
        isA<BoardReconcileRequired>(),
      );
      expect(game.onMismatchHoldComplete(mismatch.cue), isEmpty);
      expect(game.board.pairsMatched, 1);
      expect(game.board.slots[a].state, SlotState.faceDown);
      expect(game.board.slots[b].state, SlotState.faceDown);
      expect(game.phase, GamePhase.awaitingFirstPick);
      expect(
        (_pair(game, a, _partner(game, a)).single as PairMatched).pointsAwarded,
        100,
      );
    },
  );

  test('a previous mismatch callback cannot end a newer mismatch hold', () {
    final game = _game();
    _open(game);
    final b = _different(game, 0);
    final first = _pair(game, 0, b).single as PairMismatched;
    game.onMismatchHoldComplete(first.cue);
    final next = _pair(game, 0, b).single as PairMismatched;
    expect(game.onMismatchHoldComplete(first.cue), isEmpty);
    _expectLocked(game);
    game.onMismatchHoldComplete(next.cue);
    expect(game.phase, GamePhase.awaitingFirstPick);
  });

  test(
    'exhausting moves on mismatch waits for its hold and then fails once',
    () {
      final game = _game(moves: 1);
      _open(game);
      final hold = _pair(game, 0, _different(game, 0)).single as PairMismatched;
      expect(game.movesRemaining, 0);
      _expectLocked(game);
      final events = game.onMismatchHoldComplete(hold.cue);
      expect((events.last as LevelLost).reason, LossReason.movesExhausted);
      expect(game.phase, GamePhase.levelFailed);
      _expectLocked(game);
      expect(game.onMismatchHoldComplete(hold.cue), isEmpty);
      game.showSummary();
      expect(game.phase, GamePhase.postLevelSummary);
      _expectLocked(game);
    },
  );

  test('a non-clearing match on the last move fails immediately', () {
    final game = _game(moves: 1);
    _open(game);
    final events = _pair(game, 0, _partner(game, 0));
    expect(events.first, isA<PairMatched>());
    expect((events.last as LevelLost).reason, LossReason.movesExhausted);
    expect(game.board.pairsMatched, 1);
    _expectLocked(game);
  });

  test(
    'clearing on the last move wins and a score target cannot grant extra stars',
    () {
      final game = _game(rows: 1, cols: 2, moves: 1, targetScore2Star: 1);
      _open(game);
      game.advanceTime(const Duration(milliseconds: 1250));
      final events = _pair(game, 0, 1);
      final win = events.last as LevelWon;
      expect((win.stars, win.score, win.coins), (1, 530, 50));
      expect(game.board.isCleared, isTrue);
      expect(game.movesRemaining, 0);
      expect(game.phase, GamePhase.levelComplete);
      expect(game.advanceTime(const Duration(hours: 1)), isEmpty);
      _expectLocked(game);
      game.showSummary();
      expect(game.phase, GamePhase.postLevelSummary);
      _expectLocked(game);
    },
  );

  test(
    'consecutive matches apply scaled points, then bonuses and stars once',
    () {
      final game = _game();
      _open(game);
      final points = <int>[];
      LevelWon? win;
      for (var i = 0; i < 3; i++) {
        final a = _hidden(game);
        final events = _pair(game, a, _partner(game, a));
        points.add((events.first as PairMatched).pointsAwarded);
        win = events.whereType<LevelWon>().firstOrNull ?? win;
      }
      expect(points, [100, 150, 200]);
      expect(game.maxCombo, 3);
      expect((win!.stars, win.score, win.coins), (3, 1425, 100));
      expect(
        game.board.slots.every((slot) => slot.state == SlotState.matched),
        isTrue,
      );
    },
  );

  test(
    'timer ticks partition exactly and expires at zero while awaiting a tap',
    () {
      final game = _game(timerSec: 1);
      _open(game);
      expect(
        () => game.advanceTime(const Duration(microseconds: -1)),
        throwsArgumentError,
      );
      expect(game.advanceTime(const Duration(milliseconds: 333)), isEmpty);
      expect(game.advanceTime(const Duration(milliseconds: 666)), isEmpty);
      expect(game.timeRemaining, const Duration(milliseconds: 1));
      final events = game.advanceTime(const Duration(milliseconds: 1));
      expect((events.last as LevelLost).reason, LossReason.timeExpired);
      expect(game.timeRemaining, Duration.zero);
      _expectLocked(game);
      expect(game.advanceTime(const Duration(seconds: 1)), isEmpty);
    },
  );

  test(
    'timer expiration invalidates a pending second flip and hides the pair',
    () {
      final game = _game(timerSec: 1);
      _open(game);
      game.onFlip1Complete(_tap(game, 0));
      final cue = _tap(game, _partner(game, 0));
      final events = game.advanceTime(const Duration(seconds: 2));
      expect(events.map((event) => event.runtimeType), [
        BoardReconcileRequired,
        LevelLost,
      ]);
      expect(game.onFlip2Complete(cue), isEmpty);
      expect(game.board.pairsMatched, 0);
      expect(
        game.board.slots.every((slot) => slot.state == SlotState.faceDown),
        isTrue,
      );
      expect(game.movesRemaining, 10);
    },
  );

  test('timer expiration during Flash ends preview, reconciles and fails', () {
    final game = _game(timerSec: 1);
    _open(game);
    game.onFlip1Complete(_tap(game, 0));
    final flash = game.flashPeek().single as FlashPeekStarted;
    final events = game.advanceTime(const Duration(seconds: 1));
    expect(events.map((event) => event.runtimeType), [
      FlashPeekEnded,
      BoardReconcileRequired,
      LevelLost,
    ]);
    expect(game.onFlashComplete(flash.cue), isEmpty);
    expect(game.board.slots.first.state, SlotState.faceDown);
    expect(game.phase, GamePhase.levelFailed);
  });

  test(
    'Assist rounds up moves, peeks five seconds, and never ticks a timer',
    () {
      final game = _game(rows: 1, cols: 2, moves: 3, assist: true);
      final events = game.start();
      final init = events.first as LevelInitialized;
      final peek = events.last as InitialPeekStarted;
      expect((init.ranked, init.moves, init.time), (false, 5, null));
      expect(peek.cue.duration, const Duration(seconds: 5));
      game.onPeekComplete(peek.cue);
      expect(game.advanceTime(const Duration(hours: 1)), isEmpty);
      final win = _pair(game, 0, 1).last as LevelWon;
      expect((win.stars, win.score, win.coins), (2, 400, 75));
      expect(game.timeRemaining, isNull);
    },
  );

  test('unknown boss metadata does not activate a boss turn', () {
    final game = _game(
      boss: const BossConfig(
        id: 'mimic',
        name: 'Vault Mimic I',
        swapSlots: 2,
        swapEveryMoves: 4,
        telegraphMs: 1500,
      ),
    );
    _open(game);
    final b = _different(game, 0);
    for (var i = 0; i < 4; i++) {
      final miss = _pair(game, 0, b).single as PairMismatched;
      game.onMismatchHoldComplete(miss.cue);
      expect(game.phase, GamePhase.awaitingFirstPick);
    }
    expect(game.movesRemaining, 6);
  });
}
