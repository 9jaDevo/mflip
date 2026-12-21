import '../boss/boss_controller.dart';
import '../boss/boss_definition.dart';
import '../models/board_model.dart';
import '../models/game_events.dart';
import '../models/level_config.dart';
import '../models/relic_type.dart';
import '../models/seeded_random.dart';
import '../models/vault_slot.dart';
import '../scoring/economy_rules.dart';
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
  GameStateMachine(
    this.level, {
    required int seed,
    this.assistMode = false,
    BossSwapGuard? blockBossSwap,
    this.runId = '',
  }) : startingMoves = assistMode ? (level.moves * 7 + 4) ~/ 5 : level.moves,
       _timeRemaining = assistMode ? null : Duration(seconds: level.timerSec),
       _board = BoardModel.seeded(
         rows: level.rows,
         cols: level.cols,
         seed: seed,
         modifiers: level.modifiers,
       ) {
    _movesRemaining = startingMoves;
    if (level.tremor) _tremor = SeededRandom(seed + 104729);
    final definition = BossDefinition.forId(level.bossId);
    if (definition != null) {
      if (definition.maxHp > 0 && definition.maxHp != _board.totalPairs) {
        throw ArgumentError('Guardian HP must equal the number of pairs.');
      }
      _boss = BossController(definition, seed: seed, blockSwap: blockBossSwap);
    }
  }

  static const _flipDuration = Duration(milliseconds: 180);
  static const _mismatchDuration = Duration(milliseconds: 550);
  static const _flashDuration = Duration(seconds: 2);
  static const _assistPeek = Duration(seconds: 5);

  final String runId;
  int _flashUses = 0;
  int _pricedFlashUses = 0;
  bool _continued = false;
  LossReason? _loss;
  int get flashUses => _flashUses;
  int get pricedFlashUses => _pricedFlashUses;
  bool get continued => _continued;
  bool get canContinue => _loss != null && !_continued;
  Duration? get elapsedTime => _timeRemaining == null
      ? null
      : Duration(
              seconds:
                  level.timerSec +
                  (_continued ? EconomyRules.continueSeconds : 0),
            ) -
            _timeRemaining!;

  bool continueAfterLoss() {
    if (!canContinue) return false;
    _continued = true;
    _loss = null;
    _movesRemaining += EconomyRules.continueMoves;
    final time = _timeRemaining;
    if (time != null) {
      _timeRemaining =
          time + const Duration(seconds: EconomyRules.continueSeconds);
    }
    _phase = GamePhase.awaitingFirstPick;
    return true;
  }

  /// Captures input states, a fresh peek, or a resolved pair with a pending
  /// deterministic swap. A swap resumes from its warning with a fresh cue.
  Map<String, Object?>? checkpoint() {
    final stable = switch (_phase) {
      GamePhase.levelInit || GamePhase.initialPeek => 'initialPeek',
      GamePhase.awaitingFirstPick => 'awaitingFirstPick',
      GamePhase.awaitingSecondPick => 'awaitingSecondPick',
      GamePhase.flashActive => _flashReturnPhase!.name,
      GamePhase.bossTurn => 'bossTurn',
      GamePhase.levelFailed ||
      GamePhase.postLevelSummary when _loss != null => 'levelFailed',
      _ => null,
    };
    if (stable == null) return null;
    final time = _timeRemaining;
    return {
      'runId': runId,
      'levelId': level.levelId,
      'assist': assistMode,
      'phase': stable,
      'movesRemaining': _movesRemaining,
      'timerSecondsRemaining': time == null
          ? null
          : time.inMicroseconds / 1000000,
      'comboStreak': _comboStreak,
      'maxCombo': _maxCombo,
      'score': _score,
      'firstSlot': _firstSlot,
      'bossHpRemaining': bossHp,
      'bossCooldown': movesUntilBossSwap,
      'bossRandom': _boss?.randomState,
      'tremorRandom': _tremor?.state,
      'swapTargets': _swapTargets,
      'goldCoins': _goldCoins,
      'flashUsesThisLevel': _flashUses,
      'pricedFlashUses': _pricedFlashUses,
      'continued': _continued,
      'loss': _loss?.name,
      'slots': [
        for (final slot in _board.slots)
          {
            'slotId': slot.slotId,
            'relicId': slot.relicId.name,
            'state': slot.state.name,
            'modifier': slot.modifier.name,
          },
      ],
    };
  }

  factory GameStateMachine.restore(
    LevelConfig level,
    Map<String, Object?> data,
  ) {
    if (data['levelId'] != level.levelId) {
      throw const FormatException('Wrong checkpoint level');
    }
    final run = GameStateMachine(
      level,
      seed: 0,
      assistMode: data['assist'] as bool,
      runId: data['runId'] as String,
    );
    final phase = GamePhase.values.byName(data['phase'] as String);
    final slots = (data['slots'] as List<Object?>)
        .cast<Map<String, Object?>>()
        .map(
          (slot) => VaultSlot(
            slotId: slot['slotId'] as int,
            relicId: RelicType.values.byName(slot['relicId'] as String),
            state: SlotState.values.byName(slot['state'] as String),
            modifier: SlotModifier.values.byName(slot['modifier'] as String),
          ),
        )
        .toList();
    run._board = BoardModel.restore(level.rows, level.cols, slots);
    run._movesRemaining = data['movesRemaining'] as int;
    final seconds = data['timerSecondsRemaining'] as num?;
    run._timeRemaining = seconds == null
        ? null
        : Duration(microseconds: (seconds * 1000000).round());
    run._comboStreak = data['comboStreak'] as int;
    run._maxCombo = data['maxCombo'] as int;
    run._score = data['score'] as int;
    run._firstSlot = data['firstSlot'] as int?;
    final boss = run.boss;
    final bossState = data['bossRandom'] as int?;
    final cooldown = data['bossCooldown'] as int;
    if (boss != null && bossState != null) {
      run._boss = BossController.restore(boss, bossState, cooldown, null);
    } else if (boss != null || bossState != null || cooldown != 0) {
      throw const FormatException('Invalid boss state');
    }
    final tremorState = data['tremorRandom'] as int?;
    run._tremor = tremorState == null
        ? null
        : SeededRandom.restore(tremorState);
    run._swapTargets = List.unmodifiable(
      (data['swapTargets'] as List<Object?>).cast<int>(),
    );
    run._goldCoins = data['goldCoins'] as int;
    run._flashUses = data['flashUsesThisLevel'] as int;
    run._pricedFlashUses = (data['pricedFlashUses'] as int?) ?? 0;
    run._continued = (data['continued'] as bool?) ?? false;
    final loss = data['loss'] as String?;
    run._loss = loss == null ? null : LossReason.values.byName(loss);
    final failed = phase == GamePhase.levelFailed;
    final revealed = slots
        .where((s) => s.state == SlotState.faceUpTemp)
        .map((s) => s.slotId);
    if (run.runId.isEmpty ||
        run.board.isCleared ||
        run._movesRemaining < (failed ? 0 : 1) ||
        failed != (run._loss != null) ||
        (failed && run._movesRemaining > 0 && seconds != 0) ||
        run._movesRemaining >
            run.startingMoves +
                (run._goldCoins == 75 ? 2 : 0) +
                (run._continued ? EconomyRules.continueMoves : 0) ||
        (seconds == null) != run.assistMode ||
        (seconds != null &&
            (seconds < (failed ? 0 : 0.000001) ||
                seconds >
                    level.timerSec +
                        (run._continued ? EconomyRules.continueSeconds : 0))) ||
        run._comboStreak < 0 ||
        run._maxCombo < run._comboStreak ||
        run._maxCombo > run.board.pairsMatched ||
        run._score < 0 ||
        run._flashUses < 0 ||
        run._pricedFlashUses < 0 ||
        run._pricedFlashUses > run._flashUses ||
        (run._goldCoins != 0 &&
            (run._goldCoins != 75 ||
                slots
                        .where(
                          (s) =>
                              s.state == SlotState.matched &&
                              s.modifier == SlotModifier.golden,
                        )
                        .length !=
                    2)) ||
        (tremorState != null) !=
            (level.tremor &&
                run.board.pairsMatched < run.board.totalPairs ~/ 2) ||
        data['bossHpRemaining'] != run.bossHp ||
        ![
          GamePhase.levelFailed,
          GamePhase.initialPeek,
          GamePhase.awaitingFirstPick,
          GamePhase.awaitingSecondPick,
          GamePhase.bossTurn,
        ].contains(phase) ||
        (phase == GamePhase.awaitingSecondPick
            ? revealed.length != 1 || revealed.single != run._firstSlot
            : revealed.isNotEmpty || run._firstSlot != null) ||
        (phase == GamePhase.bossTurn
            ? run._swapTargets.length < 2 ||
                  (boss == null && !level.tremor) ||
                  !run._swapTargets.every(run.board.canReveal) ||
                  run._swapTargets.toSet().length != run._swapTargets.length
            : run._swapTargets.isNotEmpty)) {
      throw const FormatException('Inconsistent gameplay checkpoint');
    }
    run._phase = phase == GamePhase.initialPeek ? GamePhase.levelInit : phase;
    return run;
  }

  List<GameEvent> resume() => switch (_phase) {
    GamePhase.levelInit => start(),
    GamePhase.levelFailed => [LevelLost(_loss!)],
    GamePhase.bossTurn when _pendingCue == null => [
      BossTelegraphStarted(
        _swapTargets,
        _beginAnimation(GamePhase.bossTurn, BossDefinition.telegraphDuration),
      ),
    ],
    _ => const [],
  };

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

  BossController? _boss;
  SeededRandom? _tremor;
  int _goldCoins = 0;
  int get goldCoins => _goldCoins;
  List<int> _swapTargets = const [];
  bool _swapAnimating = false;

  BossDefinition? get boss => _boss?.definition;
  int get bossHp {
    final maxHp = boss?.maxHp ?? 0;
    return maxHp == 0 ? 0 : maxHp - _board.pairsMatched;
  }

  int get movesUntilBossSwap => _boss?.movesUntilSwap ?? 0;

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
    if (_board.slots[slotId].modifier == SlotModifier.frost) {
      _board = _board.changeFaceDownModifier(slotId, SlotModifier.none);
      return [FrostCracked(slotId), BoardReconcileRequired(_board)];
    }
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

    GoldenPairAwarded? reward;
    if (_goldCoins == 0 &&
        _board.slots[slotA].modifier == SlotModifier.golden &&
        _board.slots[slotB].modifier == SlotModifier.golden) {
      reward = GoldenPairAwarded();
      _movesRemaining += reward.moves;
      _goldCoins = reward.coins;
    }
    _board = _board.matchRevealedPair();
    _comboStreak++;
    if (_comboStreak > _maxCombo) _maxCombo = _comboStreak;
    final points = ScoreCalculator.pairPoints(_comboStreak);
    _score += points;
    return [
      PairMatched(slotA, slotB, _comboStreak, points),
      ?reward,
      if (boss?.shieldBreak == true && points >= 200) const BossShieldBroken(),
      ..._finishTurn(),
    ];
  }

  List<GameEvent> onMismatchHoldComplete(AnimationCue cue) {
    if (!_consume(GamePhase.resolvingPair, cue)) return const [];
    _board = _board.hideRevealed();
    final frost = _movesRemaining > 0 ? _boss?.frostTarget(_board) : null;
    if (frost != null) {
      _board = _board.changeFaceDownModifier(frost, SlotModifier.frost);
    }
    return [
      if (frost != null) FrostApplied(frost),
      BoardReconcileRequired(_board),
      ..._finishTurn(),
    ];
  }

  List<GameEvent> onBossTelegraphComplete(AnimationCue cue) {
    if (_swapAnimating || !_consume(GamePhase.bossTurn, cue)) return const [];
    _swapAnimating = true;
    return [
      BossSwapStarted(
        _swapTargets,
        _beginAnimation(GamePhase.bossTurn, BossDefinition.swapDuration),
      ),
    ];
  }

  List<GameEvent> onBossSwapComplete(AnimationCue cue) {
    if (!_swapAnimating || !_consume(GamePhase.bossTurn, cue)) return const [];
    final targets = _swapTargets;
    _board = _board.rotateFaceDown(targets);
    _swapTargets = const [];
    _swapAnimating = false;
    _phase = GamePhase.awaitingFirstPick;
    return [BossSwapExecuted(targets), BoardReconcileRequired(_board)];
  }

  List<GameEvent> flashPeek({bool priced = false}) {
    if (isInputLocked) return const [];
    _flashUses++;
    if (priced) _pricedFlashUses++;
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
      return [
        if (boss == BossDefinition.runicSentinel)
          const CobaltCatacombsUnlocked(),
        LevelWon(stars, _score, ScoreCalculator.coinsForStars(stars)),
      ];
    }
    if (_movesRemaining == 0) return [_lose(LossReason.movesExhausted)];
    var targets = _boss?.afterMove(_board, canAct: true);
    final random = _tremor;
    if (random != null && _board.pairsMatched == _board.totalPairs ~/ 2) {
      _tremor = null;
      final pool = [
        for (final slot in _board.slots)
          if (_board.canReveal(slot.slotId)) slot.slotId,
      ];
      if (pool.length >= 2) {
        final a = pool.removeAt(random.nextInt(pool.length));
        pool.removeWhere(
          (i) => _board.slots[i].relicId == _board.slots[a].relicId,
        );
        if (pool.isNotEmpty) {
          targets = List.unmodifiable([a, pool[random.nextInt(pool.length)]]);
        }
      }
    }
    if (targets != null && targets.isNotEmpty) {
      _swapTargets = targets;
      return [
        BossTelegraphStarted(
          targets,
          _beginAnimation(GamePhase.bossTurn, BossDefinition.telegraphDuration),
        ),
      ];
    }
    _phase = GamePhase.awaitingFirstPick;
    return const [];
  }

  LevelLost _lose(LossReason reason) {
    _phase = GamePhase.levelFailed;
    _loss = reason;
    _pendingCue = null;
    _firstSlot = null;
    _secondSlot = null;
    _flashReturnPhase = null;
    _swapTargets = const [];
    _swapAnimating = false;
    return LevelLost(reason);
  }
}
