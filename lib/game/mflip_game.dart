import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' as rive;

import '../engine/fsm/game_state_machine.dart';
import '../engine/models/board_model.dart';
import '../engine/models/game_events.dart';
import '../engine/models/level_config.dart';
import '../engine/models/vault_slot.dart';
import '../engine/progression/session_progress.dart';
import 'audio/sound_engine.dart';
import 'components/relic_art.dart';
import 'components/vault_art.dart';
import 'components/vault_box_component.dart';
import 'components/vault_rive_skin.dart';
import 'haptics/haptics_engine.dart';
import 'themes/stage_theme.dart';
import 'vfx/crypt_effects.dart';

typedef RunResult = ({
  int stars,
  int pairPoints,
  int moveBonus,
  int timeBonus,
  int total,
  int coins,
  LossReason? loss,
});

enum _CueKind { peek, first, second, mismatch, flash, telegraph, swap }

class _VisualCue {
  _VisualCue(this.kind, this.cue, [this.slots = const []]);
  final _CueKind kind;
  final AnimationCue cue;
  final List<int> slots;
  Duration elapsed = Duration.zero;

  double get progress =>
      (elapsed.inMicroseconds / cue.duration.inMicroseconds).clamp(0, 1);
}

/// Owns presentation resources and maps ordered engine events to frame-driven
/// cues. Every completion passes the original engine cue back exactly once.
class MFlipGame extends FlameGame {
  MFlipGame({
    SessionProgress? progress,
    this.useLocalEconomy = false,
    SoundEngine? sound,
    HapticsEngine? haptics,
  }) : progress = progress ?? SessionProgress(),
       sound = sound ?? SoundEngine(),
       haptics = haptics ?? HapticsEngine();

  Image? Function()? lidEmblem;
  final SoundEngine sound;
  final HapticsEngine haptics;
  final _random = math.Random();
  final SessionProgress progress;
  final bool useLocalEconomy;
  int _goldGranted = 0;
  int doubleEligibleCoins = 0;
  bool _showGoldCoins = false;
  int? get flashPrice {
    final run = _run;
    if (run == null || !useLocalEconomy) return null;
    return progress.flashPrice(run.level.levelId, run.pricedFlashUses);
  }

  double _goldEffect = 0;
  final _vaults = <VaultBoxComponent>[];
  final _bursts = <MatchBurst>[];
  GameStateMachine? _run;
  _VisualCue? _cue;
  rive.File? _riveFile;
  RelicArt? _relicArt;
  VaultArt? _art;
  Image? _room;
  final _roomPaint = Paint();
  Rect _roomSource = Rect.zero;
  Rect _roomTarget = Rect.zero;
  StageTheme stageTheme = StageTheme.sunlitCrypt;
  double _shieldEffect = 0;
  bool cobaltUnlocked = false;
  bool newHighScore = false;
  void Function(int mismatchCount)? onReconciled;
  final _swapArc = Vector2.zero();
  double _gridLeft = 0, _gridTop = 0, _stride = 0;
  Offset _indicator = Offset.zero;
  final _countdownLabels = <int, Paragraph>{};
  final _pointer = Path()
    ..moveTo(-12, -18)
    ..lineTo(0, 0)
    ..lineTo(12, -18)
    ..lineTo(0, -13)
    ..close();
  final _pointerPaint = Paint()..color = const Color(0xffffdb70);
  double _pointerTime = 0;
  final _tutorialMarker = Paint()
    ..color = const Color(0xffffdc83)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5;
  final _countdownFill = Paint()..color = const Color(0xE62C1923);
  final _countdownStroke = Paint()
    ..color = const Color(0xFFFFD588)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;
  bool _disposed = false;
  bool showingIntro = false;
  bool isReady = false;
  int get coins => progress.coins;
  RunResult? result;
  VoidCallback? onChanged;
  void Function(GameStateMachine run, GameEvent event, int earned)?
  onAchievementEvent;
  void Function(Map<String, Object?>? checkpoint, bool settled)? onCheckpoint;
  void _checkpoint() {
    final run = _run;
    if (run == null) return;
    if (result != null) {
      onCheckpoint?.call(useLocalEconomy ? run.checkpoint() : null, true);
    } else if (onCheckpoint != null) {
      final data = run.checkpoint();
      if (data != null) onCheckpoint?.call(data, false);
    }
  }

  void saveForSuspension() {
    if (result == null) _checkpoint();
  }

  GameStateMachine? get run => _run;
  List<VaultBoxComponent> get vaults => List.unmodifiable(_vaults);
  int get secondsRemaining =>
      ((_run?.timeRemaining?.inMicroseconds ?? 0) + 999999) ~/ 1000000;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    final file = await VaultRiveSkin.load();
    if (_disposed) {
      file?.dispose();
      return;
    }
    _riveFile = file;
    _relicArt = RelicArt();
    _art = VaultArt();
    sound.prepare();
    isReady = true;
    onChanged?.call();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_disposed) return;
    _resizeRoom();
    _layout();
    final cue = _cue;
    if (cue?.kind == _CueKind.swap) _animateSwap(cue!);
  }

  void _setTheme(StageTheme theme) {
    if (stageTheme == theme) return;
    stageTheme = theme;
    _roomTarget = Rect.zero;
    if (hasLayout) _resizeRoom();
  }

  void _resizeRoom() {
    final bounds = Rect.fromLTWH(0, 0, size.x, size.y);
    if (bounds != _roomTarget) {
      _roomTarget = bounds;
      _room?.dispose();
      _room = null;
      if (!bounds.isEmpty) {
        final image = paintCrypt(size.x, size.y, stageTheme);
        _room = image;
        _roomSource = Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        );
      }
    }
  }

  void prepareLevel(LevelConfig level, {bool abandoned = false}) {
    if (_disposed || (!abandoned && _run != null && result == null)) return;
    _run = null;
    _cue = null;
    _bursts.clear();
    _shieldEffect = 0;
    _goldEffect = 0;
    _goldGranted = 0;
    newHighScore = false;
    doubleEligibleCoins = 0;
    for (final vault in _vaults) {
      vault.releaseVisuals();
    }
    if (_vaults.isNotEmpty) world.removeAll(_vaults);
    _vaults.clear();
    result = null;
    _setTheme(StageTheme.forChapter(level.chapter));
  }

  void startRun(
    LevelConfig level, {
    required bool assist,
    int? seed,
    String runId = '',
    GameStateMachine? restored,
    int heat = 0,
    bool tutorial = false,
    bool autoPair = true,
    bool useWildcard = false,
    bool useShield = false,
  }) {
    if (!isReady || _disposed || (_run != null && result == null)) return;
    prepareLevel(level);
    final run = _run =
        restored ??
        GameStateMachine(
          level,
          seed: seed ?? level.canonicalSeed ?? _random.nextInt(2147483646),
          assistMode: assist,
          runId: runId,
          seedHeat: heat,
          autoPair: autoPair,
          tutorial: tutorial,
        );
    if (restored == null &&
        level.isCampaign &&
        useShield &&
        run.canShield &&
        (run.freeShield ||
            progress.spendBooster(
              Booster.bossShield,
              Booster.bossShield.coins,
            ))) {
      run.activateShield();
    }
    if (restored == null &&
        level.isCampaign &&
        useWildcard &&
        run.canWildcard &&
        progress.spendBooster(Booster.wildcard, Booster.wildcard.coins)) {
      run.armWildcard();
    }
    if (restored != null &&
        progress.settledRewards.contains('golden-award:${run.runId}')) {
      _goldGranted = run.goldCoins;
    }
    final file = _riveFile;
    for (final slot in run.board.slots) {
      _vaults.add(
        VaultBoxComponent(
          slot: slot,
          relicArt: _relicArt!,
          art: _art!,
          emblem: level.isCampaign && !level.isBoss ? lidEmblem : null,
          onPick: pick,
          canPick: canPick,
          skin: file == null ? null : VaultRiveSkin.attach(file),
        ),
      );
    }
    _layout();
    unawaited(world.addAll(_vaults));
    if (restored != null) reconcileAllVisualsFromBoardModel(run.board);
    final sequence = run.resume();
    if (sequence.isEmpty) {
      _checkpoint();
      onChanged?.call();
    } else {
      _handle(sequence);
    }
  }

  bool get hoverReady => _vaults.any((vault) => vault.hoverReady);

  void endBoardHover(PointerExitEvent event) {
    if (_disposed || !isAttached || event.kind != PointerDeviceKind.mouse) {
      return;
    }
    // Flame clears its hovered components on the next move. Once the pointer
    // leaves the GameWidget (or an overlay covers it), that move never arrives.
    final outside = convertLocalToGlobalCoordinate(Vector2(-1, -1));
    mouseDetector?.call(
      PointerHoverEvent(
        pointer: event.pointer,
        device: event.device,
        kind: event.kind,
        position: Offset(outside.x, outside.y),
      ),
    );
    if (!hoverReady) mouseCursor = SystemMouseCursors.basic;
  }

  bool canPick(int slotId) {
    final run = _run;
    return run != null &&
        !run.isInputLocked &&
        run.board.canReveal(slotId) &&
        (!run.tutorial || slotId == run.tutorialTarget);
  }

  void Function(int)? onAcceptedPick;
  void pick(int slotId) {
    if (_disposed || _run == null) return;
    final events = _run!.tapSlot(slotId);
    if (events.isNotEmpty) onAcceptedPick?.call(slotId);
    _handle(events);
  }

  void flash() {
    final run = _run;
    if (_disposed ||
        run == null ||
        run.isInputLocked ||
        !run.level.isCampaign) {
      return;
    }
    final price = flashPrice;
    final useId = [run.runId, run.flashUses].join(':');
    if (price != null &&
        !progress.spendFlash(run.level.levelId, run.pricedFlashUses, useId)) {
      return;
    }
    _handle(run.flashPeek(priced: price != null && price > 0));
  }

  bool activateBooster(Booster booster, {required bool free}) {
    final run = _run;
    if (_disposed ||
        run == null ||
        !run.level.isCampaign ||
        (!free && run.level.levelId < booster.unlock)) {
      return false;
    }
    final allowed = switch (booster) {
      Booster.magnet => run.canMagnet,
      Booster.bossShield => run.canShield,
      Booster.extraMoves => run.canContinue,
      _ => false,
    };
    if (!allowed) return false;
    if (!free && !progress.spendBooster(booster, booster.coins)) return false;
    switch (booster) {
      case Booster.magnet:
        _handle(run.useMagnet());
      case Booster.bossShield:
        run.activateShield();
        _handle([BoardReconcileRequired(run.board)]);
      case Booster.extraMoves:
        continueFromVerifiedReward();
      default:
        return false;
    }
    return true;
  }

  bool continueFromVerifiedReward() {
    final run = _run;
    if (_disposed ||
        run == null ||
        !run.level.isCampaign ||
        !run.continueAfterLoss()) {
      return false;
    }
    result = null;
    reconcileAllVisualsFromBoardModel(run.board);
    _checkpoint();
    onChanged?.call();
    return true;
  }

  void reconcileAllVisualsFromBoardModel(BoardModel model) {
    for (final slot in model.slots) {
      final vault = _vaults[slot.slotId];
      if (vault.priority != 0) vault.priority = 0;
      vault.reconcile(slot);
    }
    if (hasLayout) _layout();
    var mismatchCount = 0;
    for (final slot in model.slots) {
      final vault = _vaults[slot.slotId];
      final expected = switch (slot.state) {
        SlotState.faceDown => VaultVisual.closed,
        SlotState.faceUpTemp => VaultVisual.revealed,
        SlotState.matched => VaultVisual.matched,
      };
      if (!identical(slot, vault.snapshot) || vault.visual != expected) {
        mismatchCount++;
      }
    }
    if (mismatchCount != 0) {
      developer.log(
        'mismatchCount=$mismatchCount',
        name: 'app_error_reconcile',
      );
    }
    onReconciled?.call(mismatchCount);
  }

  void _layout() {
    final run = _run;
    if (run == null || !hasLayout) return;
    final board = run.board;
    final early = board.rows == 2;
    final gap = early ? 0.07 : .12;
    final side = math.min(
      size.x * (early ? 0.92 : .84) / (board.cols + (board.cols - 1) * gap),
      size.y * .86 / (board.rows + (board.rows - 1) * gap),
    );
    final stride = side * (1 + gap);
    final left = -(board.cols * stride - side * gap) / 2;
    final top = -(board.rows * stride - side * gap) / 2;
    _gridLeft = left;
    _gridTop = top;
    _stride = stride;
    final free = size.y / 2 + top;
    _indicator = free >= 46
        ? Offset(size.x / 2, free - 25)
        : const Offset(23, 23);
    for (final vault in _vaults) {
      final id = vault.snapshot.slotId;
      vault.size.setValues(side, side);
      vault.position.setValues(
        left + board.column(id) * stride,
        top + id ~/ board.cols * stride,
      );
    }
  }

  void _animateSwap(_VisualCue cue) {
    final cols = _run!.board.cols;
    final progress = cue.progress;
    for (var i = 0; i < cue.slots.length; i++) {
      final id = cue.slots[i];
      final destination = cue.slots[(i + 1) % cue.slots.length];
      final dx =
          (_run!.board.column(destination) - _run!.board.column(id)) * _stride;
      final dy = (destination ~/ cols - id ~/ cols) * _stride;
      _swapArc.setValues(-dy, dx);
      _swapArc.scale(
        math.sin(math.pi * progress) * .43 * _stride / _swapArc.length,
      );
      _vaults[id].position.setValues(
        _gridLeft +
            _run!.board.column(id) * _stride +
            dx * progress +
            _swapArc.x,
        _gridTop + id ~/ cols * _stride + dy * progress + _swapArc.y,
      );
    }
  }

  void _handle(List<GameEvent> events) {
    if (events.isEmpty) return;
    final run = _run!;
    for (final event in events) {
      var earned = 0;
      switch (event) {
        case LevelInitialized(:final snapshot):
          reconcileAllVisualsFromBoardModel(snapshot);
        case InitialPeekStarted(:final cue):
          _cue = _VisualCue(_CueKind.peek, cue);
          for (final vault in _vaults) {
            vault.show(VaultVisual.flash, 1);
          }
        case InitialPeekEnded():
          reconcileAllVisualsFromBoardModel(run.board);
        case CardRevealed(:final slotId, :final cue):
          for (final vault in _vaults) {
            vault.cancelPress();
          }
          final kind = run.phase == GamePhase.animatingFlip1
              ? _CueKind.first
              : _CueKind.second;
          _cue = _VisualCue(kind, cue, [slotId]);
          _vaults[slotId].reconcile(run.board.slots[slotId]);
          _vaults[slotId].show(VaultVisual.opening, 0);
          sound.play(VaultSound.flip);
          haptics.lightTap();
        case PairMatched(:final slotA, :final slotB, :final comboStreak):
          reconcileAllVisualsFromBoardModel(run.board);
          _bursts.addAll([
            MatchBurst(slotA, comboStreak),
            MatchBurst(slotB, comboStreak),
          ]);
          sound.play(VaultSound.match, combo: comboStreak);
          haptics.mediumMatch();
        case GoldenPairAwarded():
          _goldGranted = !run.level.isCampaign
              ? 0
              : progress.awardGolden(
                  event,
                  runId: run.runId.isEmpty ? null : run.runId,
                  levelId: run.level.levelId,
                );
          earned = _goldGranted;
          _showGoldCoins = _goldGranted > 0;
          _goldEffect = 1.35;
        case PairMismatched(:final slotA, :final slotB, :final cue):
          _cue = _VisualCue(_CueKind.mismatch, cue, [slotA, slotB]);
          for (final id in [slotA, slotB]) {
            _vaults[id].show(VaultVisual.mismatch, 0);
          }
          sound.play(VaultSound.mismatch);
          haptics.softRigidMismatch();
        case BossTelegraphStarted(:final targets, :final cue):
          _cue = _VisualCue(_CueKind.telegraph, cue, targets);
          for (final id in targets) {
            _vaults[id].bossWarningProgress = 0;
          }
          sound.play(VaultSound.warning);
          haptics.bossWarning();
        case BossSwapStarted(:final targets, :final cue):
          _cue = _VisualCue(_CueKind.swap, cue, targets);
          for (final id in targets) {
            _vaults[id].priority = 1;
          }
        case BossSwapExecuted() || FrostApplied():
          // The ordered reconciliation event applies the new snapshot.
          break;
        case ChainsReleased():
          break;
        case FrostCracked():
          haptics.lightTap();
          sound.play(VaultSound.flip);
        case BossShieldBroken():
          _shieldEffect = .68;
        case CobaltCatacombsUnlocked():
          cobaltUnlocked = true;
          _setTheme(StageTheme.cobaltCatacombs);
        case FlashPeekStarted(:final cue):
          _cue = _VisualCue(_CueKind.flash, cue);
          for (final vault in _vaults) {
            if (vault.snapshot.state == SlotState.faceDown) {
              vault.show(VaultVisual.flash, 1);
            }
          }
          sound.play(VaultSound.flash);
        case FlashPeekEnded():
          _cue = null;
        case BoardReconcileRequired(:final snapshot):
          reconcileAllVisualsFromBoardModel(snapshot);
        case LevelWon(:final stars, :final score):
          final moves = run.movesRemaining * 75;
          final time = (run.timeRemaining?.inSeconds ?? 0) * 10;
          newHighScore =
              run.ranked && score > progress.comparableScore(run.level);
          final first = progress.stars(run.level.levelId) == 0;
          final award = !run.level.isCampaign
              ? 0
              : progress.unlocked(run.level.levelId)
              ? progress.complete(
                  run.level,
                  event,
                  runId: run.runId.isEmpty ? null : run.runId,
                  ranked: run.ranked,
                  elapsed: run.elapsedTime,
                )
              : event.coins; // Standalone encounter fixture outside campaign.
          earned = award;
          doubleEligibleCoins =
              run.level.isCampaign &&
                  run.level.levelId <= 20 &&
                  first &&
                  !run.level.isBoss
              ? award
              : 0;
          result = (
            stars: stars,
            pairPoints: score - moves - time,
            moveBonus: moves,
            timeBonus: time,
            total: score,
            coins: award + _goldGranted,
            loss: null,
          );
          _cue = null;
          sound.play(VaultSound.win);
          haptics.heavyWin();
        case LevelLost(:final reason):
          if (run.level.isCampaign) progress.breakHeat(run.runId);
          result = (
            stars: 0,
            pairPoints: run.score,
            moveBonus: 0,
            timeBonus: 0,
            total: run.score,
            coins: 0,
            loss: reason,
          );
          _cue = null;
          sound.play(VaultSound.loss);
      }
      if (run.level.isCampaign) onAchievementEvent?.call(run, event, earned);
    }
    if (result != null) run.showSummary();
    _checkpoint();
    onChanged?.call();
  }

  @override
  void update(double dt) {
    if (showingIntro) return;
    if (_run?.tutorial == true) _pointerTime += dt;
    if (_disposed) return;
    for (final burst in _bursts) {
      burst.elapsed += dt;
    }
    _goldEffect = math.max(0, _goldEffect - dt);
    _shieldEffect = math.max(0, _shieldEffect - dt);
    _bursts.removeWhere((burst) => burst.finished);
    // Effects emitted by this frame's cue must first render at age zero.
    _advance(Duration(microseconds: (dt * 1000000).round()));
    final shake = _bursts.where((burst) => burst.combo >= 3).lastOrNull;
    camera.viewfinder.position.x = shake == null
        ? 0
        : math.sin(shake.elapsed * 57) * (1 - shake.elapsed / .68) * 2.3;
    super.update(dt);
    final cursor = hoverReady
        ? SystemMouseCursors.click
        : SystemMouseCursors.basic;
    if (mouseCursor != cursor) mouseCursor = cursor;
  }

  void _advance(Duration elapsed) {
    final run = _run;
    if (run == null || result != null) return;
    final previousSeconds = secondsRemaining;
    while (elapsed > Duration.zero && result == null) {
      final cue = _cue;
      final cueLeft = cue == null ? elapsed : cue.cue.duration - cue.elapsed;
      final step = elapsed < cueLeft ? elapsed : cueLeft;
      _handle(run.advanceTime(step));
      elapsed -= step;
      if (cue == null || !identical(cue, _cue)) break;
      cue.elapsed += step;
      switch (cue.kind) {
        case _CueKind.telegraph:
          for (final id in cue.slots) {
            _vaults[id].bossWarningProgress = cue.progress;
          }
        case _CueKind.swap:
          _animateSwap(cue);
        case _CueKind.first || _CueKind.second || _CueKind.mismatch:
          for (final id in cue.slots) {
            _vaults[id].show(
              cue.kind == _CueKind.mismatch
                  ? VaultVisual.mismatch
                  : VaultVisual.opening,
              cue.progress,
            );
          }
        case _CueKind.peek || _CueKind.flash:
          break;
      }
      if (cue.elapsed < cue.cue.duration) break;
      _cue = null;
      switch (cue.kind) {
        case _CueKind.peek:
          _handle(run.onPeekComplete(cue.cue));
        case _CueKind.first:
          run.onFlip1Complete(cue.cue);
          _checkpoint();
          reconcileAllVisualsFromBoardModel(run.board);
        case _CueKind.second:
          _handle(run.onFlip2Complete(cue.cue));
        case _CueKind.mismatch:
          _handle(run.onMismatchHoldComplete(cue.cue));
        case _CueKind.telegraph:
          _handle(run.onBossTelegraphComplete(cue.cue));
        case _CueKind.swap:
          _handle(run.onBossSwapComplete(cue.cue));
        case _CueKind.flash:
          _handle(run.onFlashComplete(cue.cue));
      }
      onChanged?.call();
    }
    if (secondsRemaining != previousSeconds) onChanged?.call();
  }

  @override
  void render(Canvas canvas) {
    final room = _room;
    if (room != null) {
      canvas.drawImageRect(room, _roomSource, _roomTarget, _roomPaint);
    }
    super.render(canvas);
    final target = _run?.tutorialTarget;
    if (target != null && target < _vaults.length) {
      final vault = _vaults[target];
      final center = size / 2 + vault.position + vault.size / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(center.x, center.y),
            width: vault.size.x + 6,
            height: vault.size.y + 6,
          ),
          const Radius.circular(8),
        ),
        _tutorialMarker,
      );
      canvas.save();
      canvas.translate(center.x, center.y - 6 + 5 * math.sin(_pointerTime * 6));
      canvas.drawPath(_pointer, _pointerPaint);
      canvas.restore();
    }
    if (!hasLayout) return;
    final center = Offset(size.x / 2, size.y / 2);
    for (final burst in _bursts) {
      final vault = _vaults[burst.slotId];
      final origin =
          center +
          Offset(
            vault.position.x + vault.size.x / 2,
            vault.position.y + vault.size.y / 2,
          );
      burst.render(canvas, origin);
    }
    final last = _bursts.lastOrNull;
    if (_goldEffect > 0) {
      _drawLabel(
        canvas,
        _showGoldCoins ? '+75 COINS   +2 MOVES' : '+2 MOVES',
        Offset(center.dx, _indicator.dy),
        15,
        _goldEffect.clamp(0, 1),
      );
    } else if (_shieldEffect > 0) {
      _drawLabel(
        canvas,
        'SHIELD BREAK',
        Offset(center.dx, _indicator.dy),
        17,
        _shieldEffect / .68,
      );
    } else if (last != null && last.combo >= 2) {
      final label = last.combo >= 3 ? '${last.combo} CHAIN!' : 'DOUBLE MATCH';
      _drawLabel(
        canvas,
        label,
        Offset(center.dx, _indicator.dy - last.elapsed * 9),
        15 + last.combo.clamp(2, 6) * 2.0,
        (1 - last.elapsed / .68).clamp(0, 1),
      );
    }
    final cue = _cue;
    if (cue != null &&
        (cue.kind == _CueKind.peek || cue.kind == _CueKind.flash)) {
      final origin = _indicator;
      canvas.drawCircle(origin, 21, _countdownFill);
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: 20),
        -math.pi / 2,
        2 * math.pi * (1 - cue.progress),
        false,
        _countdownStroke,
      );
      final remaining = (cue.cue.duration - cue.elapsed).inMicroseconds;
      final count = (remaining + 999999) ~/ 1000000;
      final label = _countdownLabels.putIfAbsent(
        count,
        () => _buildLabel('$count', 16, 1),
      );
      canvas.drawParagraph(label, origin - Offset(115, label.height / 2));
    }
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset center,
    double fontSize,
    double alpha,
  ) {
    final paragraph = _buildLabel(text, fontSize, alpha);
    canvas.drawParagraph(paragraph, center - Offset(115, paragraph.height / 2));
    paragraph.dispose();
  }

  Paragraph _buildLabel(String text, double fontSize, double alpha) =>
      (ParagraphBuilder(
              ParagraphStyle(
                textAlign: TextAlign.center,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
              ),
            )
            ..pushStyle(
              TextStyle(
                color: const Color(0xFFFFD588).withValues(alpha: alpha),
              ),
            )
            ..addText(text))
          .build()
        ..layout(const ParagraphConstraints(width: 230));

  @override
  void onDispose() {
    _disposed = true;
    isReady = false;
    onChanged = null;
    onCheckpoint = null;
    onReconciled = null;
    _cue = null;
    _bursts.clear();
    for (final vault in _vaults) {
      vault.releaseVisuals();
    }
    _vaults.clear();
    _room?.dispose();
    _room = null;
    for (final label in _countdownLabels.values) {
      label.dispose();
    }
    _countdownLabels.clear();
    _art?.dispose();
    _art = null;
    _relicArt?.dispose();
    _relicArt = null;
    _riveFile?.dispose();
    _riveFile = null;
    unawaited(sound.dispose());
    super.onDispose();
  }
}
