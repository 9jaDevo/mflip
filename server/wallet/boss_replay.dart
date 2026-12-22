import 'dart:convert';
import 'dart:io';

import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';

/// An isolated ranked run has no Heat, assistance, continues or inventory.
/// Elapsed time comes from the server ticket, including both network legs.
Map<String, int> replayBoss(List<int> taps, int elapsedMs) {
  final level = LevelGenerator().resolve(10);
  final run = GameStateMachine(level, seed: level.canonicalSeed!);
  final peek = run.start().whereType<InitialPeekStarted>().single;
  final playMs = elapsedMs - peek.cue.duration.inMilliseconds;
  if (playMs <= 0 || playMs >= level.timerSec * 1000 || taps.length > 64) {
    throw const FormatException('Invalid duration or input length');
  }
  run.onPeekComplete(peek.cue);
  // Charge the server-observed total once, before computing the time bonus.
  run.advanceTime(Duration(milliseconds: playMs));
  var minimum = 0, misses = 0, combo = 0;
  LevelWon? result;
  for (final id in taps) {
    if (id < 0 || id >= level.activeSlots) throw const FormatException();
    final first = run.phase == GamePhase.awaitingFirstPick;
    final events = run.tapSlot(id);
    if (events.isEmpty) throw const FormatException('Illegal pick');
    if (events.first is FrostCracked) continue;
    final cue = (events.single as CardRevealed).cue;
    minimum += cue.duration.inMilliseconds;
    if (first) {
      run.onFlip1Complete(cue);
      continue;
    }
    final pending = run.onFlip2Complete(cue).toList();
    for (var i = 0; i < pending.length; i++) {
      switch (pending[i]) {
        case PairMatched(:final comboStreak):
          if (comboStreak > combo) combo = comboStreak;
        case PairMismatched(:final cue):
          misses++;
          minimum += cue.duration.inMilliseconds;
          pending.addAll(run.onMismatchHoldComplete(cue));
        case BossTelegraphStarted(:final cue):
          minimum += cue.duration.inMilliseconds;
          pending.addAll(run.onBossTelegraphComplete(cue));
        case BossSwapStarted(:final cue):
          minimum += cue.duration.inMilliseconds;
          pending.addAll(run.onBossSwapComplete(cue));
        case final LevelWon win:
          result = win;
        default:
          break;
      }
    }
  }
  if (result == null ||
      !run.board.isCleared ||
      !run.ranked ||
      run.bossHp != 0 ||
      minimum > playMs) {
    throw const FormatException('Invalid boss result');
  }
  return {
    'score': result.score,
    'stars': result.stars,
    'bossMs': playMs,
    'maxCombo': combo,
    'maxMisses': misses,
  };
}

Future<void> main() async {
  try {
    final data =
        jsonDecode(await stdin.transform(utf8.decoder).join())
            as Map<String, dynamic>;
    stdout.write(
      jsonEncode(
        replayBoss(
          (data['taps'] as List).cast<int>(),
          data['elapsedMs'] as int,
        ),
      ),
    );
  } on Object {
    exitCode = 1;
  }
}
