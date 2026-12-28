import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../services/monetization/contracts.dart';

const gold = Color(0xffffd984);
const jade = Color(0xff74ead5);
const bronze = Color(0xff9b5026);
const ink = Color(0xff24141a);

class Treasure extends StatelessWidget {
  const Treasure(this.product, this.width, {super.key});
  final ShopProduct product;
  final double width;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size(width, width * .82),
      isComplex: true,
      painter: _Relief(product),
    ),
  );
}

class _Relief extends CustomPainter {
  const _Relief(this.product);
  final ShopProduct product;
  @override
  bool shouldRepaint(_Relief old) => product != old.product;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 160);
    const bright = Color(0xfffff0b0),
        amber = Color(0xffed9821),
        dark = Color(0xff612918),
        teal = Color(0xff075454);
    final fill = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void panel(
      double x,
      double y,
      double w,
      double h,
      double r,
      Color top,
      Color bottom,
      Color rim,
    ) {
      final rect = Rect.fromLTWH(x, y, w, h);
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
      fill.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [top, bottom],
      ).createShader(rect);
      canvas.drawRRect(shape, fill);
      fill.shader = null;
      canvas.drawRRect(shape, edge..color = rim);
    }

    void star(double x, double y, double radius, Color color, {int rays = 4}) {
      final path = Path()..moveTo(x, y - radius);
      for (int i = 1; i < rays * 2; i++) {
        final a = i * math.pi / rays, length = i.isEven ? radius : radius * .34;
        path.lineTo(x + math.sin(a) * length, y - math.cos(a) * length);
      }
      canvas.drawPath(path..close(), fill..color = color);
    }

    void coin(double x, double y, double angle) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      panel(-17, -13, 34, 34, 17, amber, bronze, dark);
      panel(-17, -17, 34, 34, 17, bright, amber, gold);
      canvas.drawCircle(Offset.zero, 12, edge..color = bronze);
      star(0, 0, 10, bronze);
      canvas.restore();
    }

    void stack(double x, double y, int count) {
      for (int i = 0; i < count; i++) {
        panel(x - 20, y - i * 7, 40, 10, 5, gold, amber, bronze);
      }
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y - count * 7 + 8),
          width: 38,
          height: 11,
        ),
        fill..color = bright,
      );
    }

    canvas.drawOval(
      const Rect.fromLTWH(13, 103, 136, 22),
      fill..color = const Color(0x66000000),
    );
    switch (product) {
      case ShopProduct.starter:
        canvas.save();
        canvas.translate(75, 64);
        canvas.rotate(-.12);
        panel(-52, -49, 104, 58, 15, amber, bronze, gold);
        panel(-44, -41, 88, 45, 10, ink, dark, bright);
        canvas.restore();
        for (int i = 0; i < 5; i++) {
          coin(37 + i * 21, 57 - (i % 2) * 9, i * .22);
        }
        panel(21, 64, 114, 48, 8, bronze, dark, gold);
        for (final x in [29.0, 111.0]) {
          panel(x, 63, 14, 50, 3, bright, amber, bronze);
        }
        panel(17, 59, 122, 14, 4, bright, amber, bronze);
        panel(58, 59, 40, 36, 10, gold, bronze, bright);
        panel(65, 63, 26, 26, 9, jade, teal, gold);
        star(78, 76, 11, bright);
        coin(128, 99, .25);
        coin(25, 100, -.22);
      case ShopProduct.vaultPass:
        canvas.save();
        canvas.translate(80, 66);
        canvas.rotate(-.18);
        panel(-47, -54, 94, 108, 11, gold, bronze, bright);
        panel(-41, -48, 82, 96, 9, teal, ink, amber);
        for (final r in [27.0, 33.0]) {
          canvas.drawCircle(Offset.zero, r, edge..color = gold);
        }
        star(0, 0, 39, gold, rays: 8);
        star(0, 0, 25, teal);
        star(0, 0, 19, jade);
        canvas.restore();
      case ShopProduct.boosterKit:
        for (int i = -1; i <= 1; i++) {
          canvas.save();
          canvas.translate(80 + i * 38, 76);
          canvas.rotate(i * .28);
          panel(-12, -43, 24, 27, 6, gold, bronze, bright);
          panel(
            -24,
            -24,
            48,
            60,
            18,
            [jade, const Color(0xffffbb66), const Color(0xffce94ff)][i + 1],
            ink,
            gold,
          );
          star(0, 5, 19, bright, rays: i == 0 ? 6 : 4);
          canvas.restore();
        }
      case ShopProduct.annual:
        final shield = Path()
          ..moveTo(80, 10)
          ..lineTo(129, 30)
          ..quadraticBezierTo(128, 98, 80, 119)
          ..quadraticBezierTo(32, 98, 31, 30)
          ..close();
        canvas.drawPath(shield, fill..color = teal);
        canvas.drawPath(
          shield,
          edge
            ..color = gold
            ..strokeWidth = 6,
        );
        canvas.drawCircle(const Offset(80, 60), 25, edge..color = jade);
        canvas.drawLine(const Offset(62, 42), const Offset(98, 78), edge);
      default:
        final tier = product.index - ShopProduct.smallCoins.index;
        if (tier > 0) stack(43, 94, 4 + tier);
        if (tier > 1) stack(114, 94, 8);
        stack(78, 98, 5 + 3 * tier);
        coin(58, 92, -.22);
        coin(99, 94, .27);
    }
    star(19, 36, 10, bright);
    star(141, 25, 13, gold);
    star(132, 12, 5, bright);
  }
}
