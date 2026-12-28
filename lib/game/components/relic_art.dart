import 'dart:math' as math;
import 'dart:ui';

import '../../engine/models/relic_type.dart';

/// Each relic has its own silhouette, color, and frame geometry.
final class RelicArt {
  RelicArt() : _pictures = RelicType.values.map(_record).toList();

  final List<Picture> _pictures;

  void draw(Canvas canvas, RelicType relic, Offset center, double size) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    canvas.scale(size / 100);
    canvas.drawPicture(_pictures[relic.index]);
    canvas.restore();
  }

  void dispose() {
    for (final picture in _pictures) {
      picture.dispose();
    }
  }

  static Picture _record(RelicType relic) {
    const colors = [
      Color(0xFFFFD777),
      Color(0xFF68DFC5),
      Color(0xFFFFA475),
      Color(0xFF9FE981),
      Color(0xFFF2859B),
      Color(0xFFC4ADFF),
      Color(0xFFF5E2AE),
      Color(0xFFDDEBF9),
      Color(0xFFF69A66),
      Color(0xFF82C9FF),
      Color(0xFFFFCB66),
      Color(0xFFEAC0F8),
    ];
    final color = colors[relic.index];
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // The 12 frames use six profiles and a distinct paired inset treatment.
    final sides = [4, 6, 4, 5, 3, 8, 5, 8, 6, 3, 12, 12][relic.index];
    final phase = [
      0,
      0,
      math.pi / 4,
      0,
      0,
      0,
      math.pi,
      math.pi / 8,
      math.pi / 6,
      math.pi,
      0,
      math.pi / 12,
    ][relic.index];
    final frame = Path();
    for (var i = 0; i < sides; i++) {
      final angle = -math.pi / 2 + phase + i * 2 * math.pi / sides;
      final x = 50 + math.cos(angle) * 47;
      final y = 50 + math.sin(angle) * 47;
      if (i == 0) {
        frame.moveTo(x, y);
      } else {
        frame.lineTo(x, y);
      }
    }
    frame.close();
    canvas.drawPath(frame, Paint()..color = color.withValues(alpha: .14));
    canvas.drawPath(frame, line);
    Path polygon(List<Offset> points) => Path()..addPolygon(points, true);
    final shape = switch (relic) {
      RelicType.crown => polygon(const [
        Offset(25, 34),
        Offset(37, 44),
        Offset(50, 27),
        Offset(63, 44),
        Offset(75, 34),
        Offset(69, 66),
        Offset(31, 66),
      ]),
      RelicType.scarab =>
        Path()
          ..addOval(const Rect.fromLTRB(34, 32, 66, 73))
          ..addOval(const Rect.fromLTRB(42, 24, 58, 39)),
      RelicType.hourglass => polygon(const [
        Offset(30, 26),
        Offset(70, 26),
        Offset(65, 37),
        Offset(55, 50),
        Offset(66, 64),
        Offset(70, 74),
        Offset(30, 74),
        Offset(34, 64),
        Offset(45, 50),
        Offset(34, 37),
      ]),
      RelicType.emeraldKey =>
        Path()
          ..addOval(const Rect.fromLTRB(24, 27, 54, 57))
          ..addPolygon(const [
            Offset(44, 43),
            Offset(73, 62),
            Offset(67, 71),
            Offset(60, 66),
            Offset(56, 71),
            Offset(50, 66),
            Offset(54, 60),
            Offset(41, 52),
          ], true),
      RelicType.phoenixFeather =>
        Path()
          ..moveTo(27, 76)
          ..quadraticBezierTo(28, 34, 68, 25)
          ..quadraticBezierTo(81, 46, 49, 62)
          ..lineTo(38, 62)
          ..lineTo(32, 77)
          ..close(),
      RelicType.runeOrb => Path()..addOval(const Rect.fromLTRB(27, 27, 73, 73)),
      RelicType.chalice => polygon(const [
        Offset(30, 29),
        Offset(70, 29),
        Offset(65, 46),
        Offset(55, 54),
        Offset(54, 65),
        Offset(66, 70),
        Offset(66, 75),
        Offset(34, 75),
        Offset(34, 70),
        Offset(46, 65),
        Offset(45, 54),
        Offset(35, 46),
      ]),
      RelicType.compass => polygon(const [
        Offset(50, 23),
        Offset(57, 42),
        Offset(76, 50),
        Offset(57, 57),
        Offset(50, 77),
        Offset(42, 57),
        Offset(23, 50),
        Offset(42, 42),
      ]),
      RelicType.dragonScale => polygon(const [
        Offset(50, 24),
        Offset(69, 31),
        Offset(73, 49),
        Offset(65, 65),
        Offset(50, 77),
        Offset(35, 65),
        Offset(27, 49),
        Offset(31, 31),
      ]),
      RelicType.sapphireDagger => polygon(const [
        Offset(72, 24),
        Offset(69, 45),
        Offset(52, 58),
        Offset(55, 65),
        Offset(51, 69),
        Offset(44, 63),
        Offset(32, 76),
        Offset(25, 69),
        Offset(38, 56),
        Offset(32, 50),
        Offset(37, 45),
        Offset(44, 51),
      ]),
      RelicType.sunMedallion =>
        Path()..addOval(const Rect.fromLTRB(31, 31, 69, 69)),
      RelicType.crystalSkull => polygon(const [
        Offset(31, 36),
        Offset(41, 26),
        Offset(59, 26),
        Offset(69, 36),
        Offset(73, 54),
        Offset(62, 62),
        Offset(61, 74),
        Offset(39, 74),
        Offset(38, 62),
        Offset(27, 54),
      ]),
    };
    // Keep diagonal blades clear of the sloping stamp edges.
    if (sides == 3) {
      canvas.translate(50, relic == RelicType.phoenixFeather ? 52 : 48);
      canvas.scale(.68);
      canvas.translate(-50, -50);
    }
    canvas.drawPath(shape, paint);
    final ink = Paint()
      ..color = const Color(0xFF2A1830)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    switch (relic) {
      case RelicType.scarab:
        canvas.drawLine(const Offset(50, 39), const Offset(50, 67), ink);
        for (final y in [40.0, 50.0, 59.0]) {
          canvas.drawLine(Offset(27, y - 5), Offset(36, y), line);
          canvas.drawLine(Offset(64, y), Offset(73, y - 5), line);
        }
      case RelicType.emeraldKey:
        canvas.drawCircle(const Offset(38, 42), 6, ink);
      case RelicType.runeOrb:
        canvas.drawPath(
          polygon(const [
            Offset(50, 36),
            Offset(61, 53),
            Offset(50, 62),
            Offset(39, 53),
          ]),
          ink,
        );
      case RelicType.sunMedallion:
        for (var i = 0; i < 8; i++) {
          final angle = i * math.pi / 4;
          final ray = Offset(math.cos(angle), math.sin(angle));
          canvas.drawLine(
            const Offset(50, 50) + ray * 20,
            const Offset(50, 50) + ray * 27,
            line,
          );
        }
        canvas.drawCircle(const Offset(50, 50), 9, ink);
      case RelicType.crystalSkull:
        canvas.drawCircle(const Offset(41, 48), 5, ink);
        canvas.drawCircle(const Offset(59, 48), 5, ink);
        canvas.drawLine(const Offset(50, 62), const Offset(50, 71), ink);
      default:
        canvas.drawPath(
          polygon(const [
            Offset(50, 45),
            Offset(55, 51),
            Offset(50, 57),
            Offset(45, 51),
          ]),
          ink,
        );
    }
    return recorder.endRecording();
  }
}
