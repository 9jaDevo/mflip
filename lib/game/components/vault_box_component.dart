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
    this.emblem,
    required this.art,
    required this.onPick,
    required this.canPick,
    VaultRiveSkin? skin,
  }) : _slot = slot,
       _skin = skin;

  final Image? Function()? emblem;
  static final _emblemInk = Paint()..filterQuality = FilterQuality.low;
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
  double? bossWarningProgress;
  static final _warningPaint = Paint()
    ..shader = Gradient.radial(
      const Offset(50, 52),
      69,
      const [Color(0x00fa194d), Color(0x90fa194d), Color(0x00fa194d)],
      const [0, .62, 1],
    );
  static final _warningBounds = RRect.fromLTRBR(
    6,
    8,
    94,
    92,
    const Radius.circular(14),
  );
  static final _warningEdge = Paint()
    ..color = const Color(0xffff5373)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  static final _frostPaint = Paint()
    ..color = const Color(0xffe4ffff)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;
  static final _frostCracks = Path()
    ..moveTo(50, 24)
    ..lineTo(50, 67)
    ..moveTo(31, 34)
    ..lineTo(69, 57)
    ..moveTo(69, 34)
    ..lineTo(31, 57)
    ..moveTo(44, 28)
    ..lineTo(50, 34)
    ..lineTo(56, 28)
    ..moveTo(44, 63)
    ..lineTo(50, 57)
    ..lineTo(56, 63);
  final _pressedPointers = <int>{};
  final Paint _paint = Paint();
  final Paint _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3;

  bool get hoverReady => isHovered && canPick(_slot.slotId);
  static final _hoverLight = Paint()
    ..shader = Gradient.radial(
      const Offset(50, 48),
      62,
      const [
        Color(0x00ffcc74),
        Color(0x11ffcc74),
        Color(0x42ffdfaa),
        Color(0x00ffdfaa),
      ],
      const [0, .48, .69, 1],
    );

  VaultSlot get snapshot => _slot;
  VaultVisual get visual => _visual;

  double _shatter = 0;
  void reconcile(VaultSlot slot) {
    if (_slot.modifier == SlotModifier.chained &&
        slot.modifier != SlotModifier.chained) {
      _shatter = 1;
    }
    if (_slot.relicId != slot.relicId) _clearStillFrames();
    _slot = slot;
    bossWarningProgress = null;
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
    _shatter = math.max(0, _shatter - dt * 3.5);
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
    canvas.save();
    final warning = bossWarningProgress;
    if (warning != null) {
      canvas.translate(math.sin(warning * 78) * size.x * .055, 0);
    }
    final skin = _skin;
    if (skin != null) {
      skin.render(canvas, size.x, size.y);
      canvas.scale(size.x / 100, size.y / 100);
      _drawOverlays(canvas);
      canvas.restore();
      return;
    }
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
    _drawOverlays(canvas);
    canvas.restore();
  }

  static final _links = [
    for (var i = -2; i <= 2; i++)
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(i * 16.0, 0),
          width: 22,
          height: i.isEven ? 12 : 7,
        ),
        const Radius.circular(7),
      ),
  ];

  void _drawOverlays(Canvas canvas) {
    if (_visual == VaultVisual.closed && bossWarningProgress == null) {
      final logo = emblem?.call();
      if (logo != null) {
        final width = logo.width.toDouble(), height = logo.height.toDouble();
        final scale = 16 / math.max(width, height);
        canvas.drawImageRect(
          logo,
          Rect.fromLTWH(0, 0, width, height),
          Rect.fromCenter(
            center: const Offset(34, 31),
            width: width * scale,
            height: height * scale,
          ),
          _emblemInk,
        );
      }
    }
    if (hoverReady) canvas.drawCircle(const Offset(50, 48), 62, _hoverLight);
    if (_slot.modifier == SlotModifier.frost && _visual == VaultVisual.closed) {
      canvas.drawRRect(_warningBounds, _paint..color = const Color(0xa0136cb9));
      canvas.drawRRect(
        _warningBounds,
        _edge
          ..color = const Color(0xff88e9ff)
          ..strokeWidth = 3,
      );
      _edge.strokeWidth = 1.3;
      canvas.drawPath(_frostCracks, _frostPaint);
    }
    if (_slot.modifier == SlotModifier.chained &&
            _visual == VaultVisual.closed ||
        _shatter > 0) {
      for (final direction in const [-1, 1]) {
        canvas.save();
        canvas.translate(50, 49);
        canvas.rotate(direction * .63);
        for (var i = -2; i <= 2; i++) {
          if (i == 0 && _shatter > 0) continue;
          final link = _shatter == 0
              ? _links[i + 2]
              : _links[i + 2].shift(Offset(i.sign * (1 - _shatter) * 21, 0));
          canvas.drawRRect(
            link,
            _edge
              ..strokeWidth = 8
              ..color = const Color(0xff261d33),
          );
          canvas.drawRRect(
            link,
            _edge
              ..strokeWidth = 4
              ..color = const Color(0xffcfdbed),
          );
        }
        canvas.restore();
      }
      _edge.strokeWidth = 1.3;
    }
    if ((_slot.modifier == SlotModifier.golden ||
            _slot.modifier == SlotModifier.wildcard) &&
        _visual != VaultVisual.matched) {
      canvas.drawRRect(
        _warningBounds,
        _edge
          ..color = const Color(0xffffe564)
          ..strokeWidth = 4,
      );
      _edge.strokeWidth = 1.3;
      canvas.drawCircle(
        const Offset(82, 17),
        15,
        _paint..color = const Color(0xff96380c),
      );
      canvas.drawPath(_goldStar, _paint..color = const Color(0xffffec61));
    }
    if (bossWarningProgress != null) {
      canvas.drawRect(const Rect.fromLTRB(-12, -12, 112, 112), _warningPaint);
      canvas.drawRRect(_warningBounds, _warningEdge);
    }
  }

  static final _goldStar = Path()
    ..moveTo(82, 3)
    ..lineTo(86, 13)
    ..lineTo(96, 17)
    ..lineTo(86, 21)
    ..lineTo(82, 31)
    ..lineTo(78, 21)
    ..lineTo(68, 17)
    ..lineTo(78, 13)
    ..close();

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
