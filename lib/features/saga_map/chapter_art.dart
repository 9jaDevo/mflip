import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/progression/session_progress.dart';

const chapterHeight = 1340.0;
double nodeY(int index) => 196.0 + index * 118;
double nodeX(int index) =>
    const [.48, .68, .53, .29, .4, .68, .55, .31, .41, .68][index];

/// A static painted diorama. All coordinates use a 400-unit design width.
class ChapterArt extends CustomPainter {
  const ChapterArt(this.chapter, this.current);
  final int chapter, current;
  @override
  bool shouldRepaint(ChapterArt old) =>
      old.chapter != chapter || old.current != current;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 400, 1);
    final blue = chapter == 2;
    final ink = Color(blue ? 0xff0a122c : 0xff321d31);
    final stone = Color(blue ? 0xff29467a : 0xffa75938);
    final light = Color(blue ? 0xff65c9ff : 0xffffc566);
    final sand = Color(blue ? 0xff396398 : 0xffe69751);
    final dark = Color(blue ? 0xff15254f : 0xff69313a);
    final glow = Color(blue ? 0xffafffff : 0xffffed9c);
    final brush = Paint();
    void rect(double x, double y, double w, double h, Color color) =>
        c.drawRect(Rect.fromLTWH(x, y, w, h), brush..color = color);
    void poly(Color color, List<double> p) {
      final path = Path()..moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      c.drawPath(path..close(), brush..color = color);
    }

    void halo(double x, double y, double r, Color color) {
      final area = Rect.fromCircle(center: Offset(x, y), radius: r);
      c.drawCircle(
        area.center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(area),
      );
    }

    void diamond(double x, double y, double r, Color color) =>
        poly(color, [x, y - r, x + r * .52, y, x, y + r, x - r * .52, y]);
    void crystal(double x, double y, double h, double lean) {
      c.save();
      c.translate(x, y);
      c.rotate(lean);
      c.scale(h / 100);
      poly(const Color(0xff254ac0), [
        -15,
        0,
        -21,
        -70,
        0,
        -100,
        19,
        -72,
        13,
        0,
      ]);
      poly(const Color(0xff449eff), [-15, 0, -21, -70, 0, -100, -5, -62]);
      poly(const Color(0xff97ffff), [-21, -70, 0, -100, -5, -62]);
      poly(const Color(0xff73ceff), [0, -100, 19, -72, -5, -62]);
      poly(const Color(0xff25419d), [-5, -62, 19, -72, 13, 0]);
      poly(const Color(0xff72faff), [-5, -62, 0, -64, -15, 0]);
      c.restore();
    }

    void pillar(double x, double y, double h) {
      rect(x - 14, y - h, 28, h, dark);
      rect(x - 11, y - h, 15, h, stone);
      rect(x - 11, y - h, 4, h, light);
      for (var j = 0; j < 4; j++) {
        final w = 22.0 - (j % 2) * 4;
        final dy = j < 2 ? y - h + j * 9 : y - (4 - j) * 9;
        rect(x - w, dy, w * 2, 10, dark);
        rect(x - w, dy, w * 1.45, 7, sand);
        rect(x - w, dy, w * 2, 2, light);
      }
      for (var i = 1; i < 5; i++) {
        rect(x - 13, y - h + i * h / 5, 26, 2, dark);
      }
      diamond(x - 2, y - h / 2, 12, dark);
      diamond(x - 2, y - h / 2, 6, glow);
    }

    void temple(double x, double y, double scale) {
      c.save();
      c.translate(x, y);
      c.scale(scale);
      for (var j = 0; j < 7; j++) {
        final w = 81.0 - j * 8;
        rect(-w, -j * 11.0, w * 2, 12, dark);
        rect(-w, -j * 11.0, w * 1.3, 10, stone);
        rect(-w, -j * 11.0, w * 2, 2, light);
      }
      rect(-33, -114, 66, 54, ink);
      rect(-10, -100, 20, 41, glow);
      halo(0, -76, 43, light);
      pillar(-26, -62, 52);
      pillar(26, -62, 52);
      rect(-46, -124, 92, 12, stone);
      rect(-46, -124, 92, 4, light);
      poly(sand, [-48, -124, 0, -148, 48, -124]);
      diamond(0, -132, 8, dark);
      poly(dark, [-13, -61, 13, -61, 31, 12, -31, 12]);
      for (var j = 0; j < 12; j++) {
        final w = 12.0 + j * 1.35;
        rect(-w, -60 + j * 6.0, w * 2, 3, sand);
      }
      c.restore();
    }

    final area = Offset.zero & const Size(400, chapterHeight);
    c.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink, dark, light, sand, stone, dark, stone, dark, ink],
          stops: const [0, .055, .135, .21, .36, .52, .69, .86, 1],
        ).createShader(area),
    );
    halo(128, 143, 112, glow);
    c.drawCircle(const Offset(128, 143), 33, brush..color = glow);
    for (var i = 0; i < 14; i++) {
      c.save();
      c.translate(128, 143);
      c.rotate(i * math.pi / 7);
      poly(glow.withValues(alpha: .22), [-3, 38, 3, 38, 22, 160, -7, 160]);
      c.restore();
    }
    poly(stone, [
      0,
      122,
      72,
      165,
      110,
      144,
      181,
      207,
      291,
      131,
      351,
      174,
      400,
      122,
      400,
      312,
      0,
      312,
    ]);
    poly(dark, [
      0,
      212,
      74,
      194,
      146,
      249,
      225,
      219,
      295,
      241,
      400,
      177,
      400,
      319,
      0,
      368,
    ]);
    temple(308, 250, .92);
    // Rock strata flank a river winding down the centre of the gorge.
    final rng = math.Random(71 + chapter);
    for (var i = 0; i < 40; i++) {
      final y = 285.0 + i * 26;
      final x = 180 + math.sin(i * .44) * 72;
      final next = 180 + math.sin((i + 1) * .44) * 72;
      poly(blue ? const Color(0xff1879b4) : const Color(0xff377b79), [
        x - 49,
        y,
        x + 47,
        y,
        next + 47,
        y + 27,
        next - 49,
        y + 27,
      ]);
      for (var j = 0; j < 4; j++) {
        rect(
          x - 34 + rng.nextDouble() * 59,
          y + 4 + rng.nextDouble() * 20,
          4 + rng.nextDouble() * 18,
          1.4,
          glow.withValues(alpha: .46),
        );
      }
    }
    for (var side = 0; side < 2; side++) {
      c.save();
      if (side == 1) {
        c.translate(400, 0);
        c.scale(-1, 1);
      }
      for (var i = 0; i < 12; i++) {
        final y = 221.0 + i * 100;
        final w = 64.0 + rng.nextInt(70);
        c.save();
        c.translate(0, y);
        poly(ink, [
          0,
          -71,
          w * .55,
          -42,
          w,
          -5,
          w - 8,
          67,
          w * .6,
          127,
          0,
          152,
        ]);
        poly(dark, [0, -71, w * .55, -42, w, -5, w - 27, 36, 0, 109]);
        poly(stone, [0, -71, w * .55, -42, w, -5, w - 21, 6, 0, 17]);
        poly(sand, [0, -37, w * .55, -42, w, -5, w - 21, 0, 0, 7]);
        poly(light, [0, 7, w - 21, 0, w, -5, w - 21, 3, 0, 10]);
        for (var k = 0; k < 6; k++) {
          final x = rng.nextDouble() * w * .77;
          rect(x, -rng.nextDouble() * 16, 3 + rng.nextDouble() * 11, 2, stone);
        }
        if (blue) {
          halo(29, -43, 78, const Color(0xa333ccff));
          crystal(12, 0, 80 + rng.nextDouble() * 60, .17);
          crystal(36, 0, 48 + rng.nextDouble() * 44, .45);
          crystal(22, 3, 58, -.28);
        } else if (i.isEven) {
          pillar(21, 1, 103 + rng.nextDouble() * 53);
          if (i % 4 == 0) pillar(61, -7, 79);
        } else {
          for (var j = 0; j < 9; j++) {
            c.save();
            c.translate(18, 0);
            c.rotate(j * .34 - 1.2);
            final h = 20.0 + rng.nextInt(39);
            poly(j.isEven ? const Color(0xff184643) : const Color(0xff397063), [
              -6,
              0,
              0,
              -h,
              8,
              -19,
              4,
              0,
            ]);
            c.restore();
          }
        }
        c.restore();
      }
      c.restore();
    }
    temple(310, 624, 1.04);
    temple(95, 993, .87);
    if (blue) {
      for (var i = 0; i < 14; i++) {
        final x = i * 32.0;
        poly(ink, [
          x,
          0,
          x + 31,
          0,
          x + 12,
          26 + rng.nextDouble() * (i < 3 || i > 9 ? 104 : 10),
        ]);
      }
    }
    for (var i = 0; i < 105; i++) {
      final x = rng.nextDouble() * 400, y = 110 + rng.nextDouble() * 1190;
      diamond(x, y, 1 + rng.nextDouble() * 3.4, glow.withValues(alpha: .75));
    }
    // Outline, paving and inset trail share exactly the same node centres.
    Offset point(int i) => Offset(nodeX(i) * 400, nodeY(i));
    void trail(Offset a, Offset b, bool open) {
      final mid = (a.dy + b.dy) / 2;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, mid, b.dx, mid, b.dx, b.dy);
      for (final (w, color) in [
        (30.0, ink),
        (25.0, open ? light : stone),
        (19.0, open ? sand : dark),
      ]) {
        c.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = w,
        );
      }
      final metric = path.computeMetrics().first;
      for (double d = 8; d < metric.length; d += 14) {
        final p = metric.getTangentForOffset(d)!.position;
        c.drawCircle(
          p,
          3,
          brush..color = open ? glow : light.withValues(alpha: .65),
        );
      }
    }

    if (blue) trail(const Offset(272, 0), point(0), current > 0);
    for (var i = 0; i < 9; i++) {
      trail(point(i), point(i + 1), current > i + 1);
    }
    if (!blue) trail(point(9), const Offset(272, chapterHeight), current > 10);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 400, 125),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink, ink.withValues(alpha: .86), ink.withValues(alpha: 0)],
          stops: const [0, .55, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 400, 125)),
    );
  }
}

class ChestArt extends CustomPainter {
  const ChestArt(this.state);
  final ChestState state;
  @override
  bool shouldRepaint(ChestArt old) => old.state != state;
  @override
  void paint(Canvas canvas, Size size) {
    final ready = state == ChestState.ready;
    final rim = Color(ready ? 0xffffdc74 : 0xffc3aba0);
    final p = Paint();
    void box(double x, double y, double w, double h, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          const Radius.circular(4),
        ),
        p..color = color,
      );
    }

    box(0, 2, 50, 36, const Color(0xff251224));
    box(2, 3, 46, 32, rim);
    box(5, 6, 40, 26, Color(ready ? 0xffbb4925 : 0xff67394a));
    for (final x in [9.0, 37.0]) {
      box(x, 4, 4, 29, rim);
    }
    box(1, 14, 48, 5, const Color(0xff301833));
    box(2, 14, 46, 2, rim);
    box(18, 11, 14, 14, rim);
    if (state == ChestState.claimed) {
      canvas.drawPath(
        Path()
          ..moveTo(19, 17)
          ..lineTo(24, 22)
          ..lineTo(31, 13),
        Paint()
          ..color = const Color(0xff17483f)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    } else {
      box(23, 14, 4, 8, const Color(0xff53293c));
    }
  }
}

class CrownArt extends CustomPainter {
  const CrownArt();
  @override
  bool shouldRepaint(CrownArt old) => false;
  @override
  void paint(Canvas c, Size size) {
    final path = Path()
      ..moveTo(2, 6)
      ..lineTo(11, 12)
      ..lineTo(17.5, 2)
      ..lineTo(24, 12)
      ..lineTo(33, 6)
      ..lineTo(29, 24)
      ..lineTo(6, 24)
      ..close();
    c.drawPath(
      path,
      Paint()
        ..color = const Color(0xff391931)
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke,
    );
    c.drawPath(path, Paint()..color = const Color(0xffffcf57));
    c.drawCircle(
      const Offset(17.5, 15),
      3,
      Paint()..color = const Color(0xffae263c),
    );
    c.drawLine(
      const Offset(6, 21),
      const Offset(29, 21),
      Paint()
        ..strokeWidth = 2
        ..color = const Color(0xffad5c22),
    );
  }
}
