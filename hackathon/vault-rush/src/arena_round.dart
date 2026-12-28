import 'engine/fsm/game_state_machine.dart';
import 'engine/models/game_events.dart';
import 'engine/models/vault_slot.dart';
import 'event_level.dart';

/// Drives the original engine with elapsed time supplied by the booth server.
final class ArenaRound {
  ArenaRound(int seed)
    : _game = GameStateMachine(eventLevel(seed), seed: seed) {
    _apply(_game.start());
  }

  final GameStateMachine _game;
  int _at = 0;
  int _due = 0;
  List<GameEvent> Function()? _complete;
  List<int> _marked = const [];
  String _message = 'Memorize the opening board.';
  String? _outcome;

  bool get finished => _outcome != null;

  void advance(int elapsed) {
    if (elapsed < _at || finished) return;
    while (_complete != null && _due <= elapsed && !finished) {
      _advanceTo(_due);
      final complete = _complete;
      _complete = null;
      if (!finished && complete != null) _apply(complete());
    }
    if (!finished) _advanceTo(elapsed);
  }

  void _advanceTo(int time) {
    final delta = time - _at;
    _at = time;
    _apply(_game.advanceTime(Duration(milliseconds: delta)));
  }

  void pick(int elapsed, int slot) {
    advance(elapsed);
    if (!finished) _apply(_game.tapSlot(slot));
  }

  void _schedule(
    AnimationCue cue,
    List<GameEvent> Function(AnimationCue) next,
  ) {
    _due = _at + cue.duration.inMilliseconds;
    _complete = () => next(cue);
  }

  void _apply(List<GameEvent> events) {
    for (final event in events) {
      switch (event) {
        case InitialPeekStarted(:final cue):
          _schedule(cue, _game.onPeekComplete);
        case InitialPeekEnded():
          _message = 'Find a pair. Crack the frosted vault first.';
        case CardRevealed(:final cue):
          _schedule(
            cue,
            _game.phase == GamePhase.animatingFlip1
                ? _game.onFlip1Complete
                : _game.onFlip2Complete,
          );
        case PairMatched(:final pointsAwarded, :final comboStreak):
          _message = '+$pointsAwarded points · $comboStreak× combo';
        case PairMismatched(:final cue):
          _message = 'Different relics. Remember their positions.';
          _schedule(cue, _game.onMismatchHoldComplete);
        case FrostCracked():
          _message = 'Ice broken. Flip the vault to reveal its relic.';
        case BossTelegraphStarted(:final targets, :final cue):
          _marked = targets;
          _message = 'Sentinel swap · Relics cycle to the next number.';
          _schedule(cue, _game.onBossTelegraphComplete);
        case BossSwapStarted(:final cue):
          _schedule(cue, _game.onBossSwapComplete);
        case BossSwapExecuted():
          _marked = const [];
          _message = 'The Sentinel moved those relics.';
        case LevelWon():
          _outcome = 'clear';
          _message = 'Sentinel defeated';
        case LevelLost(:final reason):
          _complete = null;
          _marked = const [];
          _outcome = reason.name;
          _message = reason == LossReason.timeExpired
              ? 'Time ran out'
              : 'No moves left';
        default:
          break;
      }
    }
  }

  Map<String, Object?> snapshot() {
    final peek = _game.phase == GamePhase.initialPeek;
    return {
      'locked': _game.isInputLocked,
      'score': _game.score,
      'pairs': _game.board.pairsMatched,
      'combo': _game.maxCombo,
      'moves': _game.movesRemaining,
      'seconds': (_game.timeRemaining!.inMilliseconds + 999) ~/ 1000,
      'outcome': _outcome,
      'message': _message,
      'slots': [
        for (final slot in _game.board.slots)
          {
            'relic': peek || slot.state != SlotState.faceDown
                ? slot.relicId.index
                : null,
            'matched': slot.state == SlotState.matched,
            'frost': slot.modifier == SlotModifier.frost,
            'swapOrder': _marked.indexOf(slot.slotId) + 1,
          },
      ],
    };
  }
}
