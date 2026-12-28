import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../mflip_palette.dart';

/// A single inert vault slot drawn with a faux 2.5D depth band.
///
/// Layout: a square face of [faceSize] on top of a darker band of
/// `faceSize * depthFraction`, so the component's height is
/// `faceSize * (1 + depthFraction)`.
///
/// Placeholder art only: no flip, reveal or match behaviour (later phases).
class VaultPlaceholder extends PositionComponent {
  VaultPlaceholder();

  /// Height of the depth band, as a fraction of the face size.
  static const double depthFraction = 0.14;

  final Paint _sidePaint = Paint()..color = MFlipPalette.vaultSide;
  final Paint _facePaint = Paint();
  final Paint _trimPaint = Paint()
    ..color = MFlipPalette.accent.withValues(alpha: 0.85)
    ..style = PaintingStyle.stroke;
  final Paint _dialPaint = Paint()
    ..color = MFlipPalette.accent
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  RRect _faceRRect = RRect.zero;
  RRect _sideRRect = RRect.zero;
  RRect _trimRRect = RRect.zero;
  Offset _dialCenter = Offset.zero;
  double _dialRadius = 0;

  double _faceSize = 0;

  /// Side length of the square face, in world units.
  double get faceSize => _faceSize;

  set faceSize(double value) {
    if (value == _faceSize) {
      return;
    }
    _faceSize = value;
    size.setValues(value, value * (1 + depthFraction));
    _rebuildGeometry();
  }

  void _rebuildGeometry() {
    final face = _faceSize;
    final depth = face * depthFraction;
    final radius = Radius.circular(face * 0.12);

    _faceRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, face, face),
      radius,
    );
    _sideRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, depth, face, face),
      radius,
    );
    final inset = face * 0.08;
    _trimRRect = _faceRRect.deflate(inset);

    _facePaint.shader = Gradient.linear(
      Offset.zero,
      Offset(0, face),
      const <Color>[MFlipPalette.vaultFaceTop, MFlipPalette.vaultFaceBottom],
    );
    _trimPaint.strokeWidth = math.max(1, face * 0.025);
    _dialPaint.strokeWidth = math.max(1, face * 0.04);
    _dialCenter = Offset(face / 2, face / 2);
    _dialRadius = face * 0.18;
  }

  @override
  void render(Canvas canvas) {
    if (_faceSize <= 0) {
      return;
    }
    canvas
      ..drawRRect(_sideRRect, _sidePaint)
      ..drawRRect(_faceRRect, _facePaint)
      ..drawRRect(_trimRRect, _trimPaint)
      ..drawCircle(_dialCenter, _dialRadius, _dialPaint)
      ..drawLine(
        _dialCenter,
        _dialCenter.translate(_dialRadius * 0.7, -_dialRadius * 0.7),
        _dialPaint,
      );
  }
}
