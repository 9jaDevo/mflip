import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/boss/boss_controller.dart';
import 'package:mflip/engine/boss/boss_definition.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/board_model.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';

GameStateMachine _run(
  BossDefinition boss,
  int seed, {
  bool Function()? block,
  bool assist = true,
}) {
  final mimic = boss == BossDefinition.vaultMimic;
  final game = GameStateMachine(
    LevelConfig(
      levelId: mimic
          ? 5
          : boss == BossDefinition.runicSentinel
          ? 10
          : 15,
      chapter: boss == BossDefinition.cobaltMimic ? 2 : 1,
      rows: 4,
      cols: mimic ? 4 : 6,
      moves: mimic ? 22 : 34,
      timerSec: mimic ? 95 : 130,
      boss: BossConfig(
        id: boss.id,
        name: boss.title,
        swapSlots: boss.maxTargets,
        swapEveryMoves: boss.interval,
        telegraphMs: 1500,
      ),
    ),
    seed: seed,
    assistMode: assist,
    blockBossSwap: block,
  );
  game.onPeekComplete(game.start().whereType<InitialPeekStarted>().single.cue);
  return game;
}

List<GameEvent> _resolve(GameStateMachine game, int a, int b) {
  for (final id in [a, b]) {
    if (game.board.slots[id].modifier == SlotModifier.frost) {
      final before = (game.phase, game.movesRemaining);
      final cracked = game.tapSlot(id);
      expect(cracked.first, isA<FrostCracked>());
      expect((game.phase, game.movesRemaining), before);
      expect(game.board.slots[id].state, SlotState.faceDown);
    }
    final flip = game.tapSlot(id).single as CardRevealed;
    if (id == a) {
      game.onFlip1Complete(flip.cue);
    } else {
      final events = game.onFlip2Complete(flip.cue);
      expect(game.onFlip2Complete(flip.cue), isEmpty);
      if (events.singleOrNull case PairMismatched(:final cue)) {
        final settled = game.onMismatchHoldComplete(cue);
        expect(game.onMismatchHoldComplete(cue), isEmpty);
        return settled;
      }
      return events;
    }
  }
  throw StateError('Unresolved pair');
}

List<GameEvent> _match(GameStateMachine game) {
  final pool = game.board.slots.where((s) => s.state == SlotState.faceDown);
  final a = pool.first;
  final b = pool.firstWhere(
    (s) => s.slotId != a.slotId && s.relicId == a.relicId,
  );
  return _resolve(game, a.slotId, b.slotId);
}

void _lock(GameStateMachine game, Random random) {
  final snapshot = game.board;
  for (var tap = 0; tap < 50; tap++) {
    expect(game.tapSlot(random.nextInt(snapshot.slots.length)), isEmpty);
  }
  expect(game.flashPeek(), isEmpty);
  expect(game.board, same(snapshot));
}

void _completeSwap(
  GameStateMachine game,
  BossTelegraphStarted warning,
  Random random,
) {
  final before = game.board;
  expect(game.phase, GamePhase.bossTurn);
  expect(warning.cue.duration.inMilliseconds, 1500);
  expect(game.onBossSwapComplete(warning.cue), isEmpty);
  _lock(game, random);
  final arc =
      game.onBossTelegraphComplete(warning.cue).single as BossSwapStarted;
  expect(arc.targets, warning.targets);
  expect(arc.cue.duration.inMilliseconds, 600);
  expect(game.onBossTelegraphComplete(warning.cue), isEmpty);
  expect(game.onBossTelegraphComplete(arc.cue), isEmpty);
  expect(game.onBossSwapComplete(warning.cue), isEmpty);
  _lock(game, random);
  final settled = game.onBossSwapComplete(arc.cue);
  expect(settled.map((e) => e.runtimeType), [
    BossSwapExecuted,
    BoardReconcileRequired,
  ]);
  expect((settled.last as BoardReconcileRequired).snapshot, same(game.board));
  expect(game.onBossSwapComplete(arc.cue), isEmpty);
  for (final slot in before.slots) {
    final index = arc.targets.indexOf(slot.slotId);
    if (index == -1) {
      expect(game.board.slots[slot.slotId], same(slot));
    } else {
      expect(slot.state, SlotState.faceDown);
      final id = arc.targets[(index + 1) % arc.targets.length];
      final moved = game.board.slots[id];
      expect(
        (moved.slotId, moved.relicId, moved.modifier),
        (id, slot.relicId, slot.modifier),
      );
    }
  }
}

void _invariants(BoardModel board) {
  final counts = <Object, int>{};
  final matched = <Object, int>{};
  for (final (id, slot) in board.slots.indexed) {
    expect(slot.slotId, id);
    counts.update(slot.relicId, (n) => n + 1, ifAbsent: () => 1);
    if (slot.state == SlotState.matched) {
      matched.update(slot.relicId, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(slot.state, isNot(SlotState.faceUpTemp));
  }
  expect(counts.length, board.totalPairs);
  expect(counts.values, everyElement(2));
  expect(matched.values, everyElement(2));
  expect(matched.length, board.pairsMatched);
}

void main() {
  for (final boss in [
    BossDefinition.runicSentinel,
    BossDefinition.cobaltMimic,
  ]) {
    test('${boss.title}: 600 randomized completed boss turns', () {
      final random = Random(4100);
      var swaps = 0, flashes = 0, frost = 0, misses = 0, matches = 0;
      var rounds = 0;
      final signatures = <String>{};
      while (swaps < 600) {
        final game = _run(boss, rounds++);
        while (game.phase == GamePhase.awaitingFirstPick && swaps < 600) {
          if (random.nextInt(3) == 0) {
            final snapshot = game.board;
            final cue = (game.flashPeek().single as FlashPeekStarted).cue;
            _lock(game, random);
            final events = game.onFlashComplete(cue);
            expect(
              (events.last as BoardReconcileRequired).snapshot,
              same(snapshot),
            );
            expect(game.onFlashComplete(cue), isEmpty);
            flashes++;
          }
          final pool = game.board.slots
              .where((s) => s.state == SlotState.faceDown)
              .toList();
          final a = pool.removeAt(random.nextInt(pool.length));
          final b = random.nextBool()
              ? pool.firstWhere((s) => s.relicId == a.relicId)
              : pool[random.nextInt(pool.length)];
          final events = _resolve(game, a.slotId, b.slotId);
          if (a.relicId == b.relicId) {
            matches++;
          } else {
            misses++;
          }
          if (events.whereType<FrostApplied>().singleOrNull case FrostApplied(
            :final slotId,
          )) {
            expect(game.board.slots[slotId].modifier, SlotModifier.frost);
            frost++;
          }
          if (events.whereType<BossTelegraphStarted>().singleOrNull
              case final warning?) {
            expect(
              (game.startingMoves - game.movesRemaining) % boss.interval,
              0,
            );
            expect(
              warning.targets.length,
              inInclusiveRange(boss.minTargets, boss.maxTargets),
            );
            signatures.add(warning.targets.join(','));
            _completeSwap(game, warning, random);
            swaps++;
          }
          _invariants(game.board);
          if (boss.maxHp > 0) expect(game.bossHp, 12 - game.board.pairsMatched);
        }
      }
      expect([flashes, misses, matches], everyElement(greaterThan(0)));
      expect(frost, boss.frostOnMismatch ? greaterThan(0) : 0);
      expect(signatures.length, greaterThan(10));
      // Emitted even under an expanded reporter to retain workload evidence.
      printOnFailure(
        'swaps=$swaps flashes=$flashes frost=$frost misses=$misses matches=$matches runs=$rounds',
      );
    });
  }

  test(
    'Mimic cadence, two injected shield blocks, and timeout in each lock',
    () {
      for (final arc in [false, true]) {
        var charges = 2;
        final game = _run(
          BossDefinition.vaultMimic,
          41,
          assist: false,
          block: () => charges > 0 && charges-- > 0,
        );
        final a = game.board.slots.first;
        final b = game.board.slots.firstWhere((s) => s.relicId != a.relicId);
        for (var i = 1; i < 12; i++) {
          final events = _resolve(game, a.slotId, b.slotId);
          expect(events.whereType<BossTelegraphStarted>(), isEmpty);
          expect(game.movesUntilBossSwap, 4 - i % 4);
        }
        final cue = _resolve(
          game,
          a.slotId,
          b.slotId,
        ).whereType<BossTelegraphStarted>().single;
        expect(cue.targets.length, 2);
        final active = arc
            ? (game.onBossTelegraphComplete(cue.cue).single as BossSwapStarted)
                  .cue
            : cue.cue;
        final before = game.board;
        expect(game.advanceTime(game.timeRemaining!).last, isA<LevelLost>());
        expect(game.onBossTelegraphComplete(active), isEmpty);
        expect(game.onBossSwapComplete(active), isEmpty);
        expect(game.board.slots, orderedEquals(before.slots));
      }
    },
  );

  test(
    'Runic HP tracks exactly 12 matches and Shield Break does not add damage',
    () {
      final game = _run(BossDefinition.runicSentinel, 7);
      for (var i = 1; i <= 12; i++) {
        final events = _match(game);
        expect(game.bossHp, 12 - i);
        expect(events.whereType<BossShieldBroken>().length, i >= 3 ? 1 : 0);
        if (events.whereType<BossTelegraphStarted>().singleOrNull
            case final warning?) {
          _completeSwap(game, warning, Random(i));
        }
        if (i == 12) {
          expect(events.whereType<CobaltCatacombsUnlocked>().length, 1);
          expect(events.whereType<LevelWon>().length, 1);
        }
      }
      expect(game.board.isCleared, isTrue);
    },
  );

  test(
    'boss selection replays from the same seed and respects small pools',
    () {
      final full = BoardModel.seeded(rows: 4, cols: 6, seed: 41);
      final tiny = BoardModel.seeded(rows: 1, cols: 2, seed: 41);
      List<Object> replay(int seed) {
        final cobalt = BossController(BossDefinition.cobaltMimic, seed: seed);
        final output = <Object>[];
        for (var i = 0; i < 30; i++) {
          output.add(cobalt.frostTarget(full)!);
          output.add(cobalt.afterMove(full, canAct: true));
        }
        return output;
      }

      expect(replay(42), replay(42));
      expect(replay(43), isNot(equals(replay(42))));
      var guardCalls = 0;
      final cobalt = BossController(
        BossDefinition.cobaltMimic,
        seed: 8,
        blockSwap: () {
          guardCalls++;
          return false;
        },
      );
      for (var i = 0; i < 3; i++) {
        expect(cobalt.afterMove(tiny, canAct: true), isEmpty);
      }
      expect(guardCalls, 0);
      final sentinel = BossController(BossDefinition.runicSentinel, seed: 8);
      for (var i = 0; i < 3; i++) {
        expect(sentinel.afterMove(tiny.reveal(0), canAct: true), isEmpty);
      }
      expect(sentinel.movesUntilSwap, 3);
    },
  );

  test('rotation rejects exposed, matched or duplicate IDs atomically', () {
    final game = _run(BossDefinition.vaultMimic, 41);
    _match(game);
    final down = game.board.slots
        .where((s) => s.state == SlotState.faceDown)
        .map((s) => s.slotId)
        .toList();
    final matched = game.board.slots.firstWhere(
      (s) => s.state == SlotState.matched,
    );
    final board = game.board.reveal(down.first);
    expect(() => board.rotateFaceDown([down[0], down[1]]), throwsArgumentError);
    expect(
      () => board.rotateFaceDown([matched.slotId, down[1]]),
      throwsArgumentError,
    );
    expect(() => board.rotateFaceDown([down[1], down[1]]), throwsArgumentError);
    expect(board.slots[down[0]].state, SlotState.faceUpTemp);
  });
}
