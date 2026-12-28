import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'engine/fsm/game_state_machine.dart';
import 'engine/models/game_events.dart';
import 'engine/models/level_config.dart';
import 'engine/models/vault_slot.dart';

@JS('vaultRushRender')
external void render(JSString snapshot);

@JS('vaultRushStart')
external set startGame(JSFunction callback);

@JS('vaultRushPick')
external set pickVault(JSFunction callback);

GameStateMachine? _run;
Timer? _cueTimer;
final _clock = Stopwatch();
int _lastTick = 0;
int _renderedSeconds = 75;
List<int> _warning = const [];
String _message = 'Study the relics before the vaults close.';
String _effect = '';

void main() {
  startGame = ((JSNumber seed) {
    _cueTimer?.cancel();
    _clock
      ..stop()
      ..reset();
    _lastTick = 0;
    _warning = const [];
    _message = 'Study the relics before the vaults close.';
    final run = GameStateMachine(
      eventLevel(seed.toDartInt),
      seed: seed.toDartInt,
    );
    _run = run;
    _apply(run, run.start());
  }).toJS;
  pickVault = ((JSNumber slot) {
    _tick();
    final run = _run;
    if (run != null) _apply(run, run.tapSlot(slot.toDartInt));
  }).toJS;
  Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  render('{"ready":true}'.toJS);
}

LevelConfig eventLevel(int seed) => LevelConfig(
  levelId: 1,
  chapter: 1,
  rows: 3,
  cols: 4,
  rules: 2,
  canonicalSeed: seed,
  moves: 20,
  timerSec: 75,
  peekSec: 4,
  mode: RunMode.challenge,
  modifiers: const {5: SlotModifier.frost},
  boss: const BossConfig(
    id: 'runic_sentinel',
    name: 'Runic Sentinel',
    swapSlots: 2,
    swapEveryMoves: 4,
    telegraphMs: 1500,
  ),
);

void _tick() {
  final run = _run;
  if (run == null || !_clock.isRunning) return;
  final now = _clock.elapsedMilliseconds;
  final events = run.advanceTime(Duration(milliseconds: now - _lastTick));
  _lastTick = now;
  if (events.isNotEmpty || _seconds(run) != _renderedSeconds) {
    _apply(run, events);
  }
}

int _seconds(GameStateMachine run) =>
    (run.timeRemaining!.inMilliseconds + 999) ~/ 1000;

void _after(
  GameStateMachine run,
  AnimationCue cue,
  List<GameEvent> Function(AnimationCue) finish,
) {
  _cueTimer?.cancel();
  _cueTimer = Timer(cue.duration, () {
    if (!identical(_run, run)) return;
    _tick();
    _apply(run, finish(cue));
  });
}

void _apply(GameStateMachine run, List<GameEvent> events) {
  _effect = '';
  for (final event in events) {
    switch (event) {
      case InitialPeekStarted(:final cue):
        _after(run, cue, (cue) {
          final next = run.onPeekComplete(cue);
          _clock.start();
          return next;
        });
      case InitialPeekEnded():
        _message =
            'Find a matching pair. Tap the frosted vault once to break the ice.';
      case CardRevealed(:final cue):
        _after(
          run,
          cue,
          run.phase == GamePhase.animatingFlip1
              ? run.onFlip1Complete
              : run.onFlip2Complete,
        );
      case PairMatched(:final comboStreak, :final pointsAwarded):
        _message = 'Match! +$pointsAwarded points · $comboStreak× combo';
        _effect = 'match';
      case PairMismatched(:final cue):
        _message = 'Different relics. Remember their positions.';
        _after(run, cue, run.onMismatchHoldComplete);
      case BossTelegraphStarted(:final targets, :final cue):
        _warning = targets;
        _message =
            'Sentinel swap! Relics move to the next numbered vault, then loop back.';
        _after(run, cue, run.onBossTelegraphComplete);
      case BossSwapStarted(:final cue):
        _effect = 'swap';
        _after(run, cue, run.onBossSwapComplete);
      case BossSwapExecuted():
        _warning = const [];
        _message = 'The Sentinel moved those relics.';
      case FrostCracked():
        _message = 'Ice broken. Flip the vault to reveal its relic.';
      case LevelWon():
        _clock.stop();
        _message = 'Sentinel defeated';
      case LevelLost(:final reason):
        _clock.stop();
        _cueTimer?.cancel();
        _warning = const [];
        _message = switch (reason) {
          LossReason.timeExpired => 'Time ran out',
          LossReason.movesExhausted => 'No moves left',
        };
      default:
        break;
    }
  }
  final peek = run.phase == GamePhase.initialPeek;
  render(
    jsonEncode({
      'phase': run.phase.name,
      'locked': run.isInputLocked,
      'score': run.score,
      'combo': run.maxCombo,
      'pairs': run.board.pairsMatched,
      'total': run.board.totalPairs,
      'moves': run.movesRemaining,
      'seconds': _renderedSeconds = _seconds(run),
      'message': _message,
      'effect': _effect,
      'slots': [
        for (final slot in run.board.slots)
          {
            'relic': peek || slot.state != SlotState.faceDown
                ? slot.relicId.index
                : null,
            'matched': slot.state == SlotState.matched,
            'frost': slot.modifier == SlotModifier.frost,
            'swapOrder': _warning.indexOf(slot.slotId) + 1,
          },
      ],
    }).toJS,
  );
}
