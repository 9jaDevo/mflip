import '../models/board_model.dart';
import '../models/game_events.dart';
import '../models/level_config.dart';
import '../scoring/score_calculator.dart';

enum GamePhase {
  levelInit,
  initialPeek,
  awaitingFirstPick,
  animatingFlip1,
  awaitingSecondPick,
  animatingFlip2,
  resolvingPair,
  bossTurn,
  flashActive,
  levelComplete,
  levelFailed,
  postLevelSummary;

  bool get isInputLocked =>
      this != awaitingFirstPick && this != awaitingSecondPick;

  bool get _clockRuns => switch (this) {
    awaitingFirstPick ||
    animatingFlip1 ||
    awaitingSecondPick ||
    animatingFlip2 ||
    resolvingPair ||
    bossTurn ||
    flashActive => true,
    _ => false,
  };
}

/// Pure Dart command-driven game loop. Callers consume returned events in order
/// after each command. Elapsed time is supplied by the host as a duration.
final class GameStateMachine {
  GameStateMachine(this.level, {required int seed, this.assistMode = false})
    : startingMoves = assistMode ? (level.moves * 7 + 4) ~/ 5 : level.moves,
      _timeRemaining = assistMode ? null : Duration(seconds: level.timerSec),
      _board = BoardModel.seeded(
        rows: level.rows,
        cols: level.cols,
        seed: seed,
        modifiers: level.modifiers,
      ) {
    _movesRemaining = startingMoves;
  }

  static const _flipDuration = Duration(milliseconds: 180);
  static const _mismatchDuration = Duration(milliseconds: 550);
  static const _flashDuration = Duration(seconds: 2);
  static const _assistPeek = Duration(seconds: 5);

  final LevelConfig level;
  final bool assistMode;
  final int startingMoves;
  bool get ranked => !assistMode;

  GamePhase _phase = GamePhase.levelInit;
  BoardModel _board;
  late int _movesRemaining;
  Duration? _timeRemaining;
  int _comboStreak = 0;
  int _maxCombo = 0;
  int _score = 0;
  int? _firstSlot;
  int? _secondSlot;
  GamePhase? _flashReturnPhase;
  AnimationCue? _pendingCue;

  GamePhase get phase => _phase;
  bool get isInputLocked => _phase.isInputLocked;
  BoardModel get board => _board;
  int get movesRemaining => _movesRemaining;
  Duration? get timeRemaining => _timeRemaining;
  int get comboStreak => _comboStreak;
  int get maxCombo => _maxCombo;
  int get score => _score;

  List<GameEvent> start() {
    if (_phase != GamePhase.levelInit) return const [];
    final duration = assistMode
        ? _assistPeek
        : Duration(
            microseconds: (level.peekSec * Duration.microsecondsPerSecond)
                .round(),
          );
    final cue = _beginAnimation(GamePhase.initialPeek, duration);
    return [
      LevelInitialized(
        levelId: level.levelId,
        snapshot: _board,
        moves: startingMoves,
        time: _timeRemaining,
        ranked: ranked,
      ),
      InitialPeekStarted(cue),
    ];
  }

  List<GameEvent> onPeekComplete(AnimationCue cue) {
    if (!_consume(GamePhase.initialPeek, cue)) return const [];
    _phase = GamePhase.awaitingFirstPick;
    return const [InitialPeekEnded()];
  }

  List<GameEvent> tapSlot(int slotId) {
    if (isInputLocked || !_board.canReveal(slotId)) return const [];
    final firstPick = _phase == GamePhase.awaitingFirstPick;
    if (firstPick) {
      _firstSlot = slotId;
    } else {
      _secondSlot = slotId;
    }
    _board = _board.reveal(slotId);
    final cue = _beginAnimation(
      firstPick ? GamePhase.animatingFlip1 : GamePhase.animatingFlip2,
      _flipDuration,
    );
    return [CardRevealed(slotId, _board.slots[slotId].relicId, cue)];
  }

  List<GameEvent> onFlip1Complete(AnimationCue cue) {
    if (_consume(GamePhase.animatingFlip1, cue)) {
      _phase = GamePhase.awaitingSecondPick;
    }
    return const [];
  }

  List<GameEvent> onFlip2Complete(AnimationCue cue) {
    if (!_consume(GamePhase.animatingFlip2, cue)) return const [];
    _phase = GamePhase.resolvingPair;
    _movesRemaining--;
    final slotA = _firstSlot!;
    final slotB = _secondSlot!;
    if (_board.slots[slotA].relicId != _board.slots[slotB].relicId) {
      _comboStreak = 0;
      final hold = _beginAnimation(GamePhase.resolvingPair, _mismatchDuration);
      return [PairMismatched(slotA, slotB, hold)];
    }

    _board = _board.matchRevealedPair();
    _comboStreak++;
    if (_comboStreak > _maxCombo) _maxCombo = _comboStreak;
    final points = ScoreCalculator.pairPoints(_comboStreak);
    _score += points;
    return [PairMatched(slotA, slotB, _comboStreak, points), ..._finishTurn()];
  }

  List<GameEvent> onMismatchHoldComplete(AnimationCue cue) {
    if (!_consume(GamePhase.resolvingPair, cue)) return const [];
    _board = _board.hideRevealed();
    return [BoardReconcileRequired(_board), ..._finishTurn()];
  }

  List<GameEvent> flashPeek() {
    if (isInputLocked) return const [];
    _flashReturnPhase = _phase;
    final cue = _beginAnimation(GamePhase.flashActive, _flashDuration);
    return [FlashPeekStarted(cue)];
  }

  List<GameEvent> onFlashComplete(AnimationCue cue) {
    if (!_consume(GamePhase.flashActive, cue)) return const [];
    _phase = _flashReturnPhase!;
    _flashReturnPhase = null;
    return [const FlashPeekEnded(), BoardReconcileRequired(_board)];
  }

  /// The timer starts after the initial peek. It runs during gameplay,
  /// including animation locks and Flash. A timeout cancels any pending cue.
  List<GameEvent> advanceTime(Duration elapsed) {
    if (elapsed.isNegative) throw ArgumentError.value(elapsed, 'elapsed');
    final remaining = _timeRemaining;
    if (!_phase._clockRuns || remaining == null) return const [];
    if (elapsed < remaining) {
      _timeRemaining = remaining - elapsed;
      return const [];
    }
    _timeRemaining = Duration.zero;
    final wasFlashing = _phase == GamePhase.flashActive;
    _board = _board.hideRevealed();
    return [
      if (wasFlashing) const FlashPeekEnded(),
      BoardReconcileRequired(_board),
      _lose(LossReason.timeExpired),
    ];
  }

  void showSummary() {
    if (_phase == GamePhase.levelComplete || _phase == GamePhase.levelFailed) {
      _phase = GamePhase.postLevelSummary;
    }
  }

  AnimationCue _beginAnimation(GamePhase phase, Duration duration) {
    _phase = phase;
    return _pendingCue = AnimationCue(duration);
  }

  bool _consume(GamePhase phase, AnimationCue cue) {
    if (_phase != phase || !identical(_pendingCue, cue)) return false;
    _pendingCue = null;
    return true;
  }

  List<GameEvent> _finishTurn() {
    _firstSlot = null;
    _secondSlot = null;
    // A clear on the last move is still a win.
    if (_board.isCleared) {
      _phase = GamePhase.levelComplete;
      final stars = ScoreCalculator.starsForClear(
        movesRemaining: _movesRemaining,
        startingMoves: startingMoves,
        maxCombo: _maxCombo,
      );
      _score += ScoreCalculator.winBonus(_movesRemaining, _timeRemaining);
      return [LevelWon(stars, _score, ScoreCalculator.coinsForStars(stars))];
    }
    if (_movesRemaining == 0) return [_lose(LossReason.movesExhausted)];
    _phase = GamePhase.awaitingFirstPick;
    return const [];
  }

  LevelLost _lose(LossReason reason) {
    _phase = GamePhase.levelFailed;
    _pendingCue = null;
    _firstSlot = null;
    _secondSlot = null;
    _flashReturnPhase = null;
    return LevelLost(reason);
  }
}
