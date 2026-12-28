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
    required this.seed,
    this.assistMode = false,
    BossSwapGuard? blockBossSwap,
    this.runId = '',
    int seedHeat = 0,
    this.tutorial = false,
    this.autoPair = true,
  }) : startingMoves = assistMode ? (level.moves * 7 + 4) ~/ 5 : level.moves,
       _timeRemaining = assistMode ? null : Duration(seconds: level.timerSec),
       _board = BoardModel.seeded(
         rows: level.rows,
         cols: level.cols,
         activeSlots: level.activeSlots,
         seed: seed,
         modifiers: level.modifiers,
       ) {
    _movesRemaining = startingMoves;
    _heat = seedHeat.clamp(0, 3);
    if (receivedHeatPair) {
      final pair = _boosterPair();
      if (pair != null && _board.totalPairs > 1) _matchHidden(pair);
    }
    if (_heat == 3 && !assistMode && !tutorial) _freeShield = true;
    if (level.tremor) _tremor = SeededRandom(seed + 104729);
    final definition = BossDefinition.forId(level.bossId);
    if (definition != null) {
      if (level.rules == 1 &&
          definition.maxHp > 0 &&
          definition.maxHp != _board.totalPairs) {
        throw ArgumentError('Guardian HP must equal the number of pairs.');
      }
      _boss = BossController(
        definition,
        intervalOverride: level.rules == 2 ? level.boss!.swapEveryMoves : null,
        seed: seed,
        blockSwap: () => _shieldSwap() || (blockBossSwap?.call() ?? false),
      );
    }
  }

  static const _flipDuration = Duration(milliseconds: 180);
  static const _mismatchDuration = Duration(milliseconds: 550);
  static const _flashDuration = Duration(seconds: 2);
  static const _assistPeek = Duration(seconds: 5);

  final String runId;
  final bool autoPair;
  bool get receivedHeatPair =>
      autoPair &&
      _heat >= 2 &&
      !assistMode &&
      !tutorial &&
      board.totalPairs > 1;
  Duration activeElapsed = Duration.zero;
  bool get practice => level.mode == RunMode.practice;
  bool get assisted => assistMode || level.assistance != Assistance.none;
  int get maxBossHp => (boss?.maxHp ?? 0) == 0
      ? 0
      : level.rules == 2
      ? board.totalPairs
      : boss!.maxHp;
  int get bossInterval => _boss?.interval ?? 0;
  final int seed;
  final _dailyTaps = <int>[];
  List<int> get dailyTaps => List.unmodifiable(_dailyTaps);
  int _misses = 0, _otherBoosters = 0, _bossSwaps = 0, _shieldsUsed = 0;
  bool _completeEvidence = true;
  bool get completeEvidence => _completeEvidence;
  int get misses => _misses;
  int get boosterUses => _flashUses + _otherBoosters + _shieldsUsed;
  int get bossSwaps => _bossSwaps;
  bool get usedShield => _shieldsUsed > 0;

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
    _otherBoosters++;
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
      'config': level.toJson(),
      'mode': level.mode.name,
      'activeMicros': activeElapsed.inMicroseconds,
      'autoPair': autoPair,
      'seed': seed,
      if (level.daily) 'dailyTaps': dailyTaps,
      'tutorial': tutorial,
      'heat': _heat,
      'shield': _shield,
      'freezeMicros': _freeze.inMicroseconds,
      'freeShield': _freeShield,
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
      'achievementRun': [
        _misses,
        _otherBoosters,
        _bossSwaps,
        _shieldsUsed,
        _completeEvidence ? 1 : 0,
      ],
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
    if (data['levelId'] != level.levelId ||
        (data['mode'] != null && data['mode'] != level.mode.name) ||
        (level.rules == 2 && level.canonicalSeed != data['seed'])) {
      throw const FormatException('Wrong checkpoint level');
    }
    final run = GameStateMachine(
      level,
      seed: (data['seed'] as int?) ?? 0,
      assistMode: data['assist'] as bool,
      runId: data['runId'] as String,
      tutorial: data['tutorial'] == true,
      autoPair: data['autoPair'] != false,
    );
    run.activeElapsed = Duration(
      microseconds: data['activeMicros'] as int? ?? 0,
    );
    final taps = (data['dailyTaps'] as List?)?.cast<int>() ?? const <int>[];
    if (taps.length > 55 || taps.any((tap) => tap < 0 || tap >= 24)) {
      throw const FormatException('Invalid daily moves');
    }
    run._dailyTaps.addAll(taps);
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
    run._board = BoardModel.restore(
      level.rows,
      level.cols,
      slots,
      activeSlots: level.activeSlots,
    );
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
      run._boss = BossController.restore(
        boss,
        bossState,
        cooldown,
        run._shieldSwap,
        level.rules == 2 ? level.boss!.swapEveryMoves : null,
      );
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
    final evidence = data['achievementRun'];
    run._completeEvidence = false;
    if (evidence is List &&
        evidence.length == 5 &&
        evidence.every((v) => v is int && v >= 0)) {
      run._misses = evidence[0] as int;
      run._otherBoosters = evidence[1] as int;
      run._bossSwaps = evidence[2] as int;
      run._shieldsUsed = evidence[3] as int;
      run._completeEvidence = evidence[4] == 1;
    }
    run._pricedFlashUses = (data['pricedFlashUses'] as int?) ?? 0;
    run._heat = ((data['heat'] as int?) ?? 0).clamp(0, 3);
    run._shield = ((data['shield'] as int?) ?? 0).clamp(0, 2);
    run._freeze = Duration(
      microseconds: ((data['freezeMicros'] as int?) ?? 0).clamp(0, 15000000),
    );
    run._freeShield = data['freeShield'] == true;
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
  final bool assistMode, tutorial;
  int _heat = 0, _shield = 0;
  Duration _freeze = Duration.zero;
  bool _freeShield = false;
  bool get shieldActive => _shield > 0 || _freeze > Duration.zero;
  bool get freeShield => _freeShield;
  bool get canShield =>
      boss != null &&
      _shield == 0 &&
      _freeze == Duration.zero &&
      (_phase == GamePhase.levelInit || !isInputLocked);
  bool activateShield() {
    if (!canShield) return false;
    _freeShield = false;
    _shield = 2;
    _shieldsUsed++;
    _freeze = const Duration(seconds: 15);
    return true;
  }

  bool _shieldSwap() {
    if (_shield == 0) return false;
    _shield--;
    return true;
  }

  List<int>? _boosterPair() {
    final pairs = <RelicType, List<int>>{};
    for (final slot in _board.slots) {
      if (_board.canReveal(slot.slotId) &&
          slot.modifier != SlotModifier.golden) {
        (pairs[slot.relicId] ??= []).add(slot.slotId);
      }
    }
    final usable = pairs.values.where((ids) => ids.length == 2).toList();
    if (usable.isEmpty) return null;
    return usable[SeededRandom(
      _board.slots.fold(
        _movesRemaining,
        (value, slot) =>
            (value * 33 + slot.relicId.index + slot.state.index) % 2147483647,
      ),
    ).nextInt(usable.length)];
  }

  void _matchHidden(List<int> pair) {
    _board = _board.reveal(pair.first).reveal(pair.last).matchRevealedPair();
  }

  int get _chainCount => _board.slots
      .where((slot) => slot.modifier == SlotModifier.chained)
      .length;

  bool get canMagnet =>
      _phase == GamePhase.awaitingFirstPick && _boosterPair() != null;

  List<GameEvent> useMagnet() {
    if (!canMagnet) return const [];
    _otherBoosters++;
    final pair = _boosterPair()!;
    final chains = _chainCount;
    _matchHidden(pair);
    final released = chains - _chainCount;
    _comboStreak++;
    if (_comboStreak > _maxCombo) _maxCombo = _comboStreak;
    final points = ScoreCalculator.pairPoints(_comboStreak);
    _score += points;
    return [
      PairMatched(pair.first, pair.last, _comboStreak, points),
      if (released > 0) ChainsReleased(released),
      BoardReconcileRequired(_board),
      ..._finishTurn(advanceBoss: false),
    ];
  }

  bool get canWildcard =>
      _phase == GamePhase.levelInit &&
      !_board.slots.any((slot) => slot.modifier == SlotModifier.wildcard) &&
      _board.slots.any(
        (slot) =>
            slot.modifier == SlotModifier.none &&
            _board.slots
                    .where(
                      (mate) =>
                          mate.relicId == slot.relicId &&
                          mate.modifier == SlotModifier.none,
                    )
                    .length ==
                2,
      );

  bool armWildcard() {
    if (!canWildcard) return false;
    _otherBoosters++;
    final relic = _board.slots
        .firstWhere(
          (slot) =>
              slot.modifier == SlotModifier.none &&
              _board.slots
                      .where(
                        (mate) =>
                            mate.relicId == slot.relicId &&
                            mate.modifier == SlotModifier.none,
                      )
                      .length ==
                  2,
        )
        .relicId;
    for (final slot in _board.slots.where((slot) => slot.relicId == relic)) {
      _board = _board.changeFaceDownModifier(
        slot.slotId,
        SlotModifier.wildcard,
      );
    }
    return true;
  }

  // Retain real relic identities in pairs. Wildcard matching exchanges the
  // hidden mate with the wildcard, then removes both wildcard markers.
  void _resolveWildcard(int first, int second) {
    final chosen = _board.slots[second], picked = _board.slots[first];
    if (chosen.modifier != SlotModifier.wildcard &&
        picked.modifier != SlotModifier.wildcard) {
      return;
    }
    final wild = chosen.modifier == SlotModifier.wildcard ? chosen : picked;
    final other = wild == chosen ? picked : chosen;
    final original = _board;
    var next = _board.hideRevealed();
    if (wild.relicId != other.relicId) {
      final mate = next.slots.firstWhere(
        (s) => s.relicId == other.relicId && s.slotId != other.slotId,
      );
      // Remove the displaced mate's seal before rotating it. The booster
      // rearranges a pair, and must not leave a chain on a matched slot.
      next = next.changeFaceDownModifier(mate.slotId, SlotModifier.none);
      next = next.rotateFaceDown([wild.slotId, mate.slotId]);
    }
    for (final slot in next.slots.where(
      (s) => s.modifier == SlotModifier.wildcard,
    )) {
      next = next.changeFaceDownModifier(slot.slotId, SlotModifier.none);
    }
    try {
      _board = BoardModel.restore(
        next.rows,
        next.cols,
        next.slots,
        activeSlots: level.activeSlots,
      ).reveal(first).reveal(second);
    } on FormatException {
      _board = original;
    }
  }

  int? get tutorialTarget {
    if (!tutorial || isInputLocked) return null;
    final first = _firstSlot;
    return _board.slots
        .firstWhere(
          (slot) =>
              _board.canReveal(slot.slotId) &&
              (first == null || slot.relicId == _board.slots[first].relicId),
        )
        .slotId;
  }

  final int startingMoves;
  bool get ranked => !assisted && level.isCampaign;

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
    final maxHp = maxBossHp;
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
    final cue = _beginAnimation(
      GamePhase.initialPeek,
      duration + Duration(milliseconds: assistMode ? 0 : 500 * _heat),
    );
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
    if (isInputLocked ||
        !_board.canReveal(slotId) ||
        (tutorial && slotId != tutorialTarget)) {
      return const [];
    }
    if (level.daily && _dailyTaps.length < 55) _dailyTaps.add(slotId);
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
    _resolveWildcard(slotA, slotB);
    if (_board.slots[slotA].relicId != _board.slots[slotB].relicId) {
      _comboStreak = 0;
      _misses++;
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
    final chains = _chainCount;
    _board = _board.matchRevealedPair();
    final released = chains - _chainCount;
    _comboStreak++;
    if (_comboStreak > _maxCombo) _maxCombo = _comboStreak;
    final points = ScoreCalculator.pairPoints(_comboStreak);
    _score += points;
    return [
      PairMatched(slotA, slotB, _comboStreak, points),
      if (released > 0) ChainsReleased(released),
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
    if (boss != null) _bossSwaps++;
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
    if (_phase._clockRuns) activeElapsed += elapsed;
    if (!_phase._clockRuns || remaining == null) return const [];
    if (_freeze > Duration.zero) {
      final frozen = elapsed < _freeze ? elapsed : _freeze;
      _freeze -= frozen;
      elapsed -= frozen;
    }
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

  List<GameEvent> _finishTurn({bool advanceBoss = true}) {
    _firstSlot = null;
    _secondSlot = null;
    // A clear on the last move is still a win.
    if (_board.isCleared) {
      _phase = GamePhase.levelComplete;
      final stars = ScoreCalculator.starsForClear(
        movesRemaining: _movesRemaining,
        startingMoves: startingMoves,
        maxCombo: _maxCombo,
        requiredCombo:
            level.rules == 2 && receivedHeatPair && board.totalPairs == 3
            ? 2
            : 3,
      );
      _score += ScoreCalculator.winBonus(_movesRemaining, _timeRemaining);
      return [
        if (level.isCampaign &&
            boss == BossDefinition.runicSentinel &&
            level.levelId == 10)
          const CobaltCatacombsUnlocked(),
        LevelWon(stars, _score, ScoreCalculator.coinsForStars(stars)),
      ];
    }
    if (_movesRemaining == 0) return [_lose(LossReason.movesExhausted)];
    var targets = advanceBoss ? _boss?.afterMove(_board, canAct: true) : null;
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
