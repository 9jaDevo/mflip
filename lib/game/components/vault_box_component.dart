import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';

import '../../engine/models/vault_slot.dart';
import 'relic_art.dart';
import 'vault_art.dart';
import 'vault_rive_skin.dart';

enum VaultVisual {
  closed,
  anticipation,
  opening,
  revealed,
  matched,
  mismatch,
  flash,
}

/// A visual projection of an immutable engine slot.
final class VaultBoxComponent extends PositionComponent
    with TapCallbacks, HoverCallbacks {
  VaultBoxComponent({
    required VaultSlot slot,
    required this.relicArt,
    required this.art,
    required this.onPick,
    required this.canPick,
    VaultRiveSkin? skin,
  }) : _slot = slot,
       _skin = skin;

  final RelicArt relicArt;
  final VaultArt art;
  final void Function(int) onPick;
  final bool Function(int) canPick;
  VaultSlot _slot;
  VaultRiveSkin? _skin;
  final _stillFrames = <VaultVisual, Picture>{};
  VaultVisual _visual = VaultVisual.closed;
  double _progress = 0;
  double _tilt = 0;
  final _pressedPointers = <int>{};
  final Paint _paint = Paint();
  final Paint _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3;

  VaultSlot get snapshot => _slot;
  VaultVisual get visual => _visual;

  void reconcile(VaultSlot slot) {
    if (_slot.relicId != slot.relicId) _clearStillFrames();
    _slot = slot;
    show(switch (slot.state) {
      SlotState.faceDown => VaultVisual.closed,
      SlotState.faceUpTemp => VaultVisual.revealed,
      SlotState.matched => VaultVisual.matched,
    }, 1);
  }

  void show(VaultVisual visual, double progress) {
    if (visual != _visual) cancelPress();
    _visual = visual;
    _progress = progress;
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (canPick(_slot.slotId)) _pressedPointers.add(event.pointerId);
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (_pressedPointers.remove(event.pointerId)) onPick(_slot.slotId);
  }

  void cancelPress() => _pressedPointers.clear();

  @override
  void onTapCancel(TapCancelEvent event) {
    _pressedPointers.remove(event.pointerId);
  }

  @override
  void update(double dt) {
    super.update(dt);
    final target =
        (_pressedPointers.isNotEmpty || isHovered) && canPick(_slot.slotId)
        ? math.pi / 45
        : 0.0;
    _tilt += (target - _tilt) * (dt * 22).clamp(0.0, 1.0);
    _skin?.sync(
      (_visual == VaultVisual.closed && target > 0
              ? VaultVisual.anticipation
              : _visual)
          .index,
      _slot.relicId.index,
      _slot.modifier.index,
    );
    _skin?.update(dt);
  }

  @override
  void onRemove() {
    releaseVisuals();
    super.onRemove();
  }

  void releaseVisuals() {
    _skin?.dispose();
    _skin = null;
    _clearStillFrames();
  }

  void _clearStillFrames() {
    for (final picture in _stillFrames.values) {
      picture.dispose();
    }
    _stillFrames.clear();
  }

  @override
  void render(Canvas canvas) {
    if (size.x <= 0 || size.y <= 0) return;
    final skin = _skin;
    if (skin != null) {
      skin.render(canvas, size.x, size.y);
      return;
    }
    canvas.save();
    canvas.scale(size.x / 100, size.y / 100);
    canvas.translate(50, 48);
    canvas.rotate(_tilt);
    canvas.translate(-50, -48);
    final open = switch (_visual) {
      VaultVisual.closed || VaultVisual.anticipation => 0.0,
      VaultVisual.opening => _spring(_progress),
      VaultVisual.mismatch => 1 - ((_progress - .74) / .26).clamp(0.0, 1.0),
      _ => 1.0,
    };
    if (_visual == VaultVisual.mismatch) {
      canvas.translate(math.sin(_progress * 45) * (1 - _progress) * 5, 0);
    }
    if (_visual == VaultVisual.matched) canvas.translate(0, 3);
    if (_visual == VaultVisual.opening || _visual == VaultVisual.mismatch) {
      _drawVault(canvas, open);
    } else {
      final picture = _stillFrames.putIfAbsent(_visual, () {
        final recorder = PictureRecorder();
        _drawVault(Canvas(recorder), open);
        return recorder.endRecording();
      });
      canvas.drawPicture(picture);
    }
    canvas.restore();
  }

  static double _spring(double progress) {
    final t = progress - 1;
    return 1 + 2.70158 * t * t * t + 1.70158 * t * t;
  }

  void _drawVault(Canvas canvas, double open) {
    final lit = _visual == VaultVisual.matched || _visual == VaultVisual.flash;

    if (lit) {
      canvas.drawRect(
        const Rect.fromLTRB(-12, -12, 112, 112),
        _paint
          ..shader = Gradient.radial(const Offset(50, 50), 62, const [
            Color(0x99ffb541),
            Color(0x00ffb541),
          ]),
      );
    }
    art.body(canvas);
    if (open > .2) {
      relicArt.draw(
        canvas,
        _slot.relicId,
        const Offset(50, 51),
        56 * open.clamp(0.0, 1.0),
      );
    }
    art.lid(canvas, open);
    if (_visual == VaultVisual.matched) {
      canvas.drawPath(
        Path()
          ..moveTo(6, 55)
          ..lineTo(6, 71)
          ..lineTo(18, 83)
          ..lineTo(82, 83)
          ..lineTo(94, 71)
          ..lineTo(94, 55),
        _edge
          ..color = const Color(0xffffe286)
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        const Offset(50, 84),
        7,
        _paint
          ..shader = null
          ..color = const Color(0xffffdc78),
      );
      canvas.drawPath(
        Path()
          ..moveTo(46, 84)
          ..lineTo(49, 87)
          ..lineTo(54, 81),
        _edge..color = const Color(0xff512422),
      );
    }
  }
}
