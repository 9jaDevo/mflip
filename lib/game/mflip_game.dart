import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:rive/rive.dart' as rive;

import '../engine/fsm/game_state_machine.dart';
import '../engine/models/board_model.dart';
import '../engine/models/game_events.dart';
import '../engine/models/level_config.dart';
import '../engine/models/vault_slot.dart';
import '../engine/scoring/score_calculator.dart';
import 'audio/sound_engine.dart';
import 'components/relic_art.dart';
import 'components/vault_art.dart';
import 'components/vault_box_component.dart';
import 'components/vault_rive_skin.dart';
import 'haptics/haptics_engine.dart';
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

enum _CueKind { peek, first, second, mismatch, flash }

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
  MFlipGame({SoundEngine? sound, HapticsEngine? haptics})
    : sound = sound ?? SoundEngine(),
      haptics = haptics ?? HapticsEngine();

  final SoundEngine sound;
  final HapticsEngine haptics;
  final _random = math.Random();
  final _bestStars = <int, int>{};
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
  Offset _indicator = Offset.zero;
  final _countdownLabels = <int, Paragraph>{};
  final _countdownFill = Paint()..color = const Color(0xE62C1923);
  final _countdownStroke = Paint()
    ..color = const Color(0xFFFFD588)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;
  bool _disposed = false;
  bool isReady = false;
  int coins = 500;
  RunResult? result;
  VoidCallback? onChanged;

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
    final bounds = Rect.fromLTWH(0, 0, size.x, size.y);
    if (bounds != _roomTarget) {
      _roomTarget = bounds;
      _room?.dispose();
      _room = null;
      if (!bounds.isEmpty) {
        final image = paintCrypt(size.x, size.y);
        _room = image;
        _roomSource = Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        );
      }
    }
    _layout();
  }

  void startRun(LevelConfig level, {required bool assist, int? seed}) {
    if (!isReady || _disposed || (_run != null && result == null)) return;
    _cue = null;
    _bursts.clear();
    for (final vault in _vaults) {
      vault.releaseVisuals();
    }
    world.removeAll(_vaults);
    _vaults.clear();
    result = null;
    final run = _run = GameStateMachine(
      level,
      seed: seed ?? _random.nextInt(2147483646),
      assistMode: assist,
    );
    final file = _riveFile;
    for (final slot in run.board.slots) {
      _vaults.add(
        VaultBoxComponent(
          slot: slot,
          relicArt: _relicArt!,
          art: _art!,
          onPick: pick,
          canPick: canPick,
          skin: file == null ? null : VaultRiveSkin.attach(file),
        ),
      );
    }
    _layout();
    unawaited(world.addAll(_vaults));
    _handle(run.start());
  }

  bool canPick(int slotId) {
    final run = _run;
    return run != null && !run.isInputLocked && run.board.canReveal(slotId);
  }

  void pick(int slotId) {
    if (!_disposed && _run != null) _handle(_run!.tapSlot(slotId));
  }

  void flash() {
    if (!_disposed && _run != null) _handle(_run!.flashPeek());
  }

  void reconcileAllVisualsFromBoardModel(BoardModel model) {
    for (final slot in model.slots) {
      _vaults[slot.slotId].reconcile(slot);
    }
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
    final free = size.y / 2 + top;
    _indicator = free >= 46
        ? Offset(size.x / 2, free - 25)
        : const Offset(23, 23);
    for (final vault in _vaults) {
      final id = vault.snapshot.slotId;
      vault.size.setValues(side, side);
      vault.position.setValues(
        left + id % board.cols * stride,
        top + id ~/ board.cols * stride,
      );
    }
  }

  void _handle(List<GameEvent> events) {
    if (events.isEmpty) return;
    final run = _run!;
    for (final event in events) {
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
        case PairMismatched(:final slotA, :final slotB, :final cue):
          _cue = _VisualCue(_CueKind.mismatch, cue, [slotA, slotB]);
          for (final id in [slotA, slotB]) {
            _vaults[id].show(VaultVisual.mismatch, 0);
          }
          sound.play(VaultSound.mismatch);
          haptics.softRigidMismatch();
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
        case LevelWon(:final stars, :final score, :final coins):
          final moves = run.movesRemaining * 75;
          final time = (run.timeRemaining?.inSeconds ?? 0) * 10;
          final previous = _bestStars[run.level.levelId] ?? 0;
          final award = previous == 0
              ? coins
              : stars > previous
              ? coins - ScoreCalculator.coinsForStars(previous)
              : previous == 3
              ? 0
              : 10;
          if (stars > previous) _bestStars[run.level.levelId] = stars;
          this.coins += award;
          result = (
            stars: stars,
            pairPoints: score - moves - time,
            moveBonus: moves,
            timeBonus: time,
            total: score,
            coins: award,
            loss: null,
          );
          _cue = null;
          sound.play(VaultSound.win);
          haptics.heavyWin();
        case LevelLost(:final reason):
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
    }
    if (result != null) run.showSummary();
    onChanged?.call();
  }

  @override
  void update(double dt) {
    if (_disposed) return;
    for (final burst in _bursts) {
      burst.elapsed += dt;
    }
    _bursts.removeWhere((burst) => burst.finished);
    // Effects emitted by this frame's cue must first render at age zero.
    _advance(Duration(microseconds: (dt * 1000000).round()));
    final shake = _bursts.where((burst) => burst.combo >= 3).lastOrNull;
    camera.viewfinder.position.x = shake == null
        ? 0
        : math.sin(shake.elapsed * 57) * (1 - shake.elapsed / .68) * 2.3;
    super.update(dt);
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
      for (final id in cue.slots) {
        _vaults[id].show(
          cue.kind == _CueKind.mismatch
              ? VaultVisual.mismatch
              : VaultVisual.opening,
          cue.progress,
        );
      }
      if (cue.elapsed < cue.cue.duration) break;
      _cue = null;
      switch (cue.kind) {
        case _CueKind.peek:
          _handle(run.onPeekComplete(cue.cue));
        case _CueKind.first:
          run.onFlip1Complete(cue.cue);
          reconcileAllVisualsFromBoardModel(run.board);
        case _CueKind.second:
          _handle(run.onFlip2Complete(cue.cue));
        case _CueKind.mismatch:
          _handle(run.onMismatchHoldComplete(cue.cue));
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
    if (last != null && last.combo >= 2) {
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
