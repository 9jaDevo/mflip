// Repeatable bounded-memory player model for tuning, not a human win-rate forecast.
import 'dart:io';
import 'package:mflip/engine/adaptive/performance_history.dart';

import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/seeded_random.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/engine/progression/session_progress.dart';

LevelWon? play(
  LevelConfig level,
  SessionProgress progress,
  int attempt,
  int recall,
  bool spend, {
  PerformanceHistory? history,
}) {
  final rng = SeededRandom(level.levelId * 337 + attempt);
  final game = GameStateMachine(
    level,
    assistMode: level.assistance == Assistance.full,
    seed: level.canonicalSeed!,
    runId: 'model-$attempt',
  );
  var won = false;
  try {
    game.onPeekComplete(
      game.start().whereType<InitialPeekStarted>().single.cue,
    );
    final memory = <int, int>{};
    void observe(int id) {
      memory.remove(id);
      memory[id] = game.board.slots[id].relicId.index;
      if (memory.length > recall) memory.remove(memory.keys.first);
    }

    void study() {
      final pool = List.generate(game.board.slots.length, (i) => i);
      while (pool.isNotEmpty) {
        observe(pool.removeAt(rng.nextInt(pool.length)));
      }
    }

    study();
    bool used = false;
    for (int move = 0; move < game.startingMoves + 2; move++) {
      if (game.advanceTime(const Duration(seconds: 3)).isNotEmpty) return null;
      if (spend &&
          !used &&
          level.levelId >= 3 &&
          game.misses >= 2 &&
          progress.spendFlash(level.levelId, 0, 'model-$attempt')) {
        final flash = game.flashPeek().single as FlashPeekStarted;
        study();
        game.onFlashComplete(flash.cue);
        used = true;
      }
      final available = game.board.slots
          .where((s) => game.board.canReveal(s.slotId))
          .map((s) => s.slotId)
          .toList();
      int choose({int? mate}) {
        for (final id in available) {
          final remembered = memory[id];
          if (remembered == null) continue;
          if (mate == null
              ? available.any((j) => j != id && memory[j] == remembered)
              : remembered == memory[mate]) {
            return id;
          }
        }
        final unknown = available.where((i) => !memory.containsKey(i)).toList();
        final pool = unknown.isEmpty ? available : unknown;
        return pool[rng.nextInt(pool.length)];
      }

      AnimationCue pick(int id) {
        if (game.board.slots[id].modifier == SlotModifier.frost) {
          game.tapSlot(id);
        }
        final event = game.tapSlot(id).single as CardRevealed;
        observe(id);
        available.remove(id);
        return event.cue;
      }

      final a = choose();
      game.onFlip1Complete(pick(a));
      final b = choose(mate: a);
      var events = game.onFlip2Complete(pick(b));
      if (events.first is PairMismatched) {
        events = game.onMismatchHoldComplete(
          (events.first as PairMismatched).cue,
        );
      } else {
        memory.remove(a);
        memory.remove(b);
      }
      for (final e in events) {
        if (e is GoldenPairAwarded) {
          progress.awardGolden(e, levelId: level.levelId, runId: game.runId);
        }
        if (e is LevelWon) {
          won = true;
          return e;
        }
        if (e is LevelLost) return null;
        if (e is BossTelegraphStarted) {
          for (final target in e.targets) {
            memory.remove(target);
          }
          if (game.advanceTime(const Duration(milliseconds: 2100)).isNotEmpty) {
            return null;
          }
          final arc =
              game.onBossTelegraphComplete(e.cue).single as BossSwapStarted;
          game.onBossSwapComplete(arc.cue);
        }
      }
    }
    return null;
  } finally {
    history?.finish(game, won: won);
  }
}

void main(List<String> args) {
  final assisted = args.contains('--assist');
  final generator = LevelGenerator();
  for (final (recall, spend) in [
    (2, false),
    (4, false),
    (8, false),
    (16, false),
    (16, true),
    (24, false),
  ]) {
    if (assisted && recall != 2) continue;
    final history = PerformanceHistory();
    final p = SessionProgress();
    var attempts = 0, spent = 0, first = 0, failed = 0;
    final byBand = <int, int>{};
    for (var id = 1; id <= 1000; id++) {
      final base = generator.resolve(id);
      var l = base;
      LevelWon? win;
      for (int retry = 0; retry < 10 && win == null; retry++) {
        final before = p.coins;
        if (assisted) l = PerformanceHistory.assist(base, history.offer(id));
        win = play(
          l,
          p,
          ++attempts,
          recall,
          spend,
          history: assisted ? history : null,
        );
        if (assisted && id == 75) {
          stdout.writeln(
            '75 attempt=${retry + 1} aid=${l.assistance.name} win=${win != null}',
          );
        }
        if (before > p.coins) spent += before - p.coins;
        if (win != null && retry == 0) first++;
        if (win == null) failed++;
      }
      if (win == null) break;
      p.complete(l, win, runId: 'model-$attempts');
      p.claim(id, DateTime.utc(2026));
      if ([20, 100, 250, 500, 1000].contains(id)) byBand[id] = p.coins;
    }
    stdout.writeln(
      'recall=$recall flash=$spend cleared=${p.completed.length} first=$first failures=$failed spent=$spent balance=${p.coins} checkpoints=$byBand',
    );
  }
}
