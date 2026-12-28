import 'dart:math' as math;
import 'dart:ui';

import '../themes/stage_theme.dart';

/// Cached architecture and floor engravings. Sized once per orientation.
Image paintCrypt(double width, double height, StageTheme theme) {
  final recorder = PictureRecorder();
  final scale = math.min(2.0, 1920 / math.max(width, height));
  final c = Canvas(recorder)..scale(scale);
  final unit = math.min(width, height);
  final center = Offset(width / 2, height / 2);
  final bounds = Rect.fromLTWH(0, 0, width, height);
  final stone = Paint();
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = unit * .003;
  c.drawRect(
    bounds,
    stone
      ..shader = Gradient.radial(
        center,
        math.max(width, height) * .7,
        [
          theme.roomColor(0xff724034),
          theme.roomColor(0xff372132),
          theme.roomColor(0xff110e1d),
        ],
        const [0, .55, 1],
      ),
  );
  final rng = math.Random(32);
  final block = unit * .22;
  for (var row = 0; row * block / 2 < height; row++) {
    for (var x = -block * (row % 2) * .5; x < width; x += block) {
      final brick = Rect.fromLTWH(
        x,
        row * block / 2,
        block,
        block / 2,
      ).deflate(.65);
      c.drawRRect(
        RRect.fromRectAndRadius(brick, const Radius.circular(3)),
        stone
          ..shader = null
          ..color = rng.nextBool()
              ? theme.roomColor(0x1310061d)
              : theme.roomColor(0x2110061d),
      );
      c.drawLine(
        brick.topLeft,
        brick.topRight,
        line..color = theme.roomColor(0x15ffb369),
      );
    }
  }
  c.save();
  c.translate(center.dx, center.dy);
  c.scale(unit);
  line.strokeWidth = .003;
  for (final r in [.32, .43, .45, .52, .54, .61]) {
    c.drawCircle(Offset.zero, r, line..color = theme.roomColor(0x55855040));
  }
  for (var i = 0; i < 32; i++) {
    c.drawLine(const Offset(0, .54), const Offset(0, .61), line);
    c.drawPath(
      Path()
        ..moveTo(-.018, .47)
        ..lineTo(0, .50)
        ..lineTo(.018, .47)
        ..lineTo(0, .48)
        ..close(),
      line..color = theme.roomColor(0x558e5a45),
    );
    if (i.isEven) c.drawLine(const Offset(0, .46), const Offset(0, .51), line);
    c.rotate(math.pi / 16);
  }
  c.restore();
  line.strokeWidth = unit * .004;
  // Twin fluted piers with stepped capitals and a voussoir arch.
  final shaft = unit * .092;
  for (var i = 0; i < 2; i++) {
    c.save();
    if (i == 1) {
      c.translate(width, 0);
      c.scale(-1, 1);
    }
    void course(double y, double w, double h) {
      c.drawRect(
        Rect.fromLTWH(0, y, w, h),
        stone
          ..shader = Gradient.linear(
            Offset.zero,
            Offset(w, 0),
            [
              theme.roomColor(0xff1b1123),
              theme.roomColor(0xff6d4039),
              theme.roomColor(0xff392031),
              theme.roomColor(0xff89503c),
            ],
            const [0, .35, .75, 1],
          ),
      );
      c.drawLine(
        Offset(0, y),
        Offset(w, y),
        line..color = theme.roomColor(0xffac7045),
      );
      c.drawLine(
        Offset(0, y + h),
        Offset(w, y + h),
        line..color = theme.roomColor(0xff1a101f),
      );
    }

    course(0, shaft * .8, height);
    for (final t in [.16, .38, .6]) {
      c.drawLine(
        Offset(shaft * t, 0),
        Offset(shaft * t, height),
        line
          ..strokeWidth = shaft * .095
          ..color = theme.roomColor(0x80311a27),
      );
    }
    line.strokeWidth = unit * .004;
    for (var j = 0; j < 4; j++) {
      final h = shaft * .18;
      final w = shaft * (1.35 - j * .15);
      course(height * .11 + j * h, w, h);
      course(height * .89 - (j + 1) * h, w, h);
    }
    c.restore();
  }
  c.save();
  c.translate(width / 2, height * .19);
  c.scale(width * .53, height * .22);
  for (var i = 0; i < 19; i++) {
    c.drawArc(
      const Rect.fromLTRB(-1, -1, 1, 1),
      math.pi + i * math.pi / 19,
      .158,
      false,
      line
        ..strokeWidth = .22
        ..color = i.isEven
            ? theme.roomColor(0xff53303a)
            : theme.roomColor(0xff402534),
    );
  }
  c.drawArc(
    const Rect.fromLTRB(-.88, -.88, .88, .88),
    math.pi,
    math.pi,
    false,
    line
      ..strokeWidth = .012
      ..color = theme.roomColor(0xff976042),
  );
  c.restore();
  final sun = Offset(width / 2, height * .046);
  for (var i = 0; i < 16; i++) {
    final ray = Offset(math.cos(i * math.pi / 8), math.sin(i * math.pi / 8));
    c.drawLine(
      sun + ray * unit * .04,
      sun + ray * unit * (i.isEven ? 0.075 : .054),
      line
        ..strokeWidth = unit * .005
        ..color = theme.roomColor(0xffcb8144),
    );
  }
  c.drawCircle(
    sun,
    unit * .031,
    stone
      ..shader = null
      ..color = theme.roomColor(0xffffd080),
  );
  c.drawRect(
    bounds,
    stone
      ..shader = Gradient.radial(sun, unit * .36, [
        theme.roomColor(0xafffa63c),
        theme.roomColor(0x00fc8730),
      ]),
  );
  for (final t in [-.30, -.13, .05]) {
    c.drawPath(
      Path()..addPolygon([
        Offset(width * (.48 + t), 0),
        Offset(width * (.54 + t), 0),
        Offset(width * (1.25 + t), height),
        Offset(width * (.8 + t), height),
      ], true),
      stone
        ..shader = Gradient.linear(Offset.zero, bounds.bottomLeft, [
          theme.roomColor(0x37ffcc77),
          theme.roomColor(0x00ffad46),
        ]),
    );
  }
  stone
    ..shader = null
    ..color = theme.roomColor(0x65ffd580);
  for (var i = 0; i < 115; i++) {
    c.drawCircle(
      Offset(rng.nextDouble() * width, rng.nextDouble() * height),
      .3 + rng.nextDouble() * .8,
      stone,
    );
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(
    (width * scale).ceil(),
    (height * scale).ceil(),
  );
  picture.dispose();
  return image;
}

final class MatchBurst {
  MatchBurst(this.slotId, this.combo);
  final int slotId;
  final int combo;
  final paint = Paint();
  double elapsed = 0;

  bool get finished => elapsed >= .68;

  void render(Canvas canvas, Offset origin) {
    final progress = elapsed / .68;

    for (var i = 0; i < 8 + combo.clamp(0, 6) * 3; i++) {
      final angle = i * 2.399963;
      final distance = (22 + i % 5 * 8) * progress;
      final offset =
          origin +
          Offset(
            math.cos(angle) * distance,
            math.sin(angle) * distance + progress * progress * 14,
          );
      paint.color =
          (i.isEven ? const Color(0xFFFFDC78) : const Color(0xFFFFA244))
              .withValues(alpha: (1 - progress).clamp(0.0, 1.0));
      canvas.drawCircle(
        offset,
        (i.isEven ? 2.6 : 1.5) * (1 - progress) + .3,
        paint,
      );
    }
  }
}
