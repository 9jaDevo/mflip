import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/boss/boss_definition.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/engine/progression/session_progress.dart';

final levels = LevelConfig.decodeList(
  File('assets/levels/levels_1_to_20.json').readAsStringSync(),
);
GameStateMachine start(int level, [int seed = 41]) {
  final game = GameStateMachine(levels[level - 1], seed: seed);
  game.onPeekComplete(game.start().whereType<InitialPeekStarted>().single.cue);
  return game;
}

List<GameEvent> play(GameStateMachine g, int a, int b) {
  AnimationCue tap(int i) {
    if (g.board.slots[i].modifier == SlotModifier.frost) {
      final phase = g.phase, moves = g.movesRemaining;
      expect(g.tapSlot(i).first, isA<FrostCracked>());
      expect((g.phase, g.movesRemaining), (phase, moves));
    }
    return (g.tapSlot(i).single as CardRevealed).cue;
  }

  g.onFlip1Complete(tap(a));
  final cue = tap(b);
  final events = g.onFlip2Complete(cue);
  expect(g.onFlip2Complete(cue), isEmpty);
  return events;
}

void swap(GameStateMachine g, List<GameEvent> events) {
  final warning = events.whereType<BossTelegraphStarted>().single;
  final before = g.board;
  expect(g.tapSlot(warning.targets.first), isEmpty);
  expect(g.flashPeek(), isEmpty);
  final arc = g.onBossTelegraphComplete(warning.cue).single as BossSwapStarted;
  expect(g.onBossTelegraphComplete(warning.cue), isEmpty);
  expect(g.board, same(before));
  expect(g.onBossSwapComplete(arc.cue).last, isA<BoardReconcileRequired>());
  expect(g.onBossSwapComplete(arc.cue), isEmpty);
  for (final id in warning.targets) {
    expect(before.slots[id].modifier, isNot(SlotModifier.chained));
    expect(before.slots[id].state, SlotState.faceDown);
  }
}

void main() {
  test('campaign follows the Blueprint and registered encounters', () {
    expect(levels.map((l) => l.levelId), List<int>.generate(20, (i) => i + 1));
    expect(levels.map((l) => l.moves), [
      10,
      12,
      16,
      22,
      22,
      27,
      27,
      26,
      26,
      34,
      34,
      33,
      33,
      32,
      34,
      36,
      35,
      34,
      32,
      36,
    ]);
    expect(levels.map((l) => l.timerSec), [
      45,
      60,
      75,
      90,
      95,
      105,
      105,
      100,
      100,
      130,
      120,
      120,
      120,
      120,
      130,
      125,
      125,
      125,
      125,
      125,
    ]);
    expect(levels.where((l) => l.tremor).single.levelId, 9);
    for (final l in levels.skip(5)) {
      expect(
        (l.rows, l.cols, l.chapter),
        (4, l.levelId < 10 ? 5 : 6, l.levelId <= 10 ? 1 : 2),
      );
      expect(LevelConfig.fromJson(l.toJson()).toJson(), l.toJson());
    }
    for (final b in BossDefinition.values) {
      final l = levels[b.index * 5 + 4];
      expect(
        (l.bossId, l.boss!.swapSlots, l.boss!.swapEveryMoves),
        (b.id, b.maxTargets, b.interval),
      );
    }
  });
  test('golden pair pays once even with duplicate completion and Flash', () {
    final game = start(7);
    final gold = game.board.slots.where(
      (s) => s.modifier == SlotModifier.golden,
    );
    expect(gold.length, 2);
    final event = play(
      game,
      gold.first.slotId,
      gold.last.slotId,
    ).whereType<GoldenPairAwarded>().single;
    final session = SessionProgress()
      ..awardGolden(event)
      ..awardGolden(event);
    expect(session.coins, 575);
    expect(game.movesRemaining, 28);
    expect(game.goldCoins, 75);
    expect(game.tapSlot(gold.first.slotId), isEmpty);
    game.onFlashComplete((game.flashPeek().single as FlashPeekStarted).cue);
    expect(game.goldCoins, 75);
  });
  test(
    'frost crack during second pick preserves first and consumes no move',
    () {
      final g = start(8);
      final first = g.tapSlot(0).single as CardRevealed;
      g.onFlip1Complete(first.cue);
      expect(g.tapSlot(1).first, isA<FrostCracked>());
      expect(g.board.slots.first.state, SlotState.faceUpTemp);
      expect(g.movesRemaining, 26);
      expect(g.tapSlot(1).single, isA<CardRevealed>());
    },
  );
  test(
    'all campaign boards clear across seeds, exact orthogonal releases and one halfway Tremor',
    () {
      for (var seed = 0; seed < 60; seed++) {
        for (final level in levels) {
          final g = start(level.levelId, seed);
          var swaps = 0;
          while (!g.board.isCleared) {
            final before = g.board;
            final free = before.slots.where((s) => before.canReveal(s.slotId));
            final a = free
                .firstWhere(
                  (s) => free.any(
                    (t) => t.slotId != s.slotId && s.relicId == t.relicId,
                  ),
                )
                .slotId;
            final b = free
                .firstWhere(
                  (t) => t.slotId != a && t.relicId == before.slots[a].relicId,
                )
                .slotId;
            for (final s in before.slots.where(
              (s) => s.modifier == SlotModifier.chained,
            )) {
              expect(g.tapSlot(s.slotId), isEmpty);
            }
            final events = play(g, a, b);
            expect(g.board.pairsMatched, before.pairsMatched + 1);
            for (final s in before.slots.where(
              (s) => s.modifier == SlotModifier.chained,
            )) {
              final i = s.slotId, w = before.cols;
              final adjacent = [a, b].any(
                (j) => (i % w - j % w).abs() + (i ~/ w - j ~/ w).abs() == 1,
              );
              expect(
                g.board.slots[i].modifier,
                adjacent ? SlotModifier.none : SlotModifier.chained,
              );
            }
            if (g.phase == GamePhase.bossTurn) {
              swaps++;
              if (level.tremor) {
                expect(g.board.pairsMatched, 5);
                expect(
                  events
                      .whereType<BossTelegraphStarted>()
                      .single
                      .targets
                      .length,
                  2,
                );
              }
              swap(g, events);
              if (level.tremor) {
                final slots = g.board.slots.where(
                  (s) => g.board.canReveal(s.slotId),
                );
                final miss =
                    play(
                          g,
                          slots.first.slotId,
                          slots
                              .firstWhere(
                                (s) => s.relicId != slots.first.relicId,
                              )
                              .slotId,
                        ).single
                        as PairMismatched;
                g.onMismatchHoldComplete(miss.cue);
                expect(g.phase, GamePhase.awaitingFirstPick);
              }
            }
          }
          if (level.tremor) expect(swaps, 1);
          expect(g.phase, GamePhase.levelComplete);
          if (level.isBoss) expect(g.bossHp, 0);
        }
      }
    },
  );
  test(
    'linear unlock, replay caps, six one-shot chests and stacked session keys',
    () {
      final p = SessionProgress();
      final now = DateTime.utc(2026);
      expect(
        () => p.complete(levels.last, const LevelWon(3, 100, 100)),
        throwsStateError,
      );
      for (final l in levels) {
        final n = l.levelId;
        expect(p.current, n);
        expect(p.claim(n, now), isNull);
        expect(
          p.complete(l, const LevelWon(3, 100, 100)),
          l.isBoss ? 250 : 100,
        );
        expect(p.complete(l, const LevelWon(1, 50, 50)), 0);
        expect(p.stars(n), 3);
        if ([3, 7, 10, 13, 17, 20].contains(n)) {
          expect(p.chest(n), ChestState.ready);
          final balance = p.coins;
          final reward = p.claim(n, now)!;
          expect(p.chest(n), ChestState.claimed);
          expect(p.claim(n, now), isNull);
          expect(p.coins, balance + reward.coins);
        } else {
          expect(p.claim(n, now), isNull);
        }
      }
      expect(p.unlimitedKeysUntilUtc, now.add(const Duration(minutes: 130)));
      for (final b in Booster.values) {
        expect(
          p.boosterCount(b),
          b == Booster.magnet || b == Booster.extraMoves ? 0 : 2,
        );
      }
      expect(p.unlocked(21), isTrue);
      expect(SessionProgress().current, 1);
    },
  );
}
