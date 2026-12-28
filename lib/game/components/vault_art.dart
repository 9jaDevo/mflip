import 'dart:math' as math;
import 'dart:ui';

/// A single set of sprites per game. The hinge transforms only the lid.
final class VaultArt {
  final _body = _sprite(_paintBody);
  final _lid = _sprite(_paintLid);
  final _rim = _sprite((c) {
    c.drawPath(_octagon(9, 5, 82, 17, 6), _shade(_metal, top: 4, bottom: 21));
    c.drawPath(
      _octagon(13, 8, 74, 12, 4),
      _shade(const [_copper, _dark], top: 6, bottom: 20),
    );
    for (final x in [21.0, 69.0]) {
      c.drawRect(
        Rect.fromLTWH(x, 13, 10, 10),
        _shade(_metal, top: 12, bottom: 22),
      );
    }
  });
  final _ink = Paint();
  static const _source = Rect.fromLTWH(0, 0, 400, 400);
  static const _target = Rect.fromLTWH(0, 0, 100, 100);

  static Image _sprite(void Function(Canvas) draw) {
    final recorder = PictureRecorder();
    draw(Canvas(recorder)..scale(4));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(400, 400);
    picture.dispose();
    return image;
  }

  void body(Canvas canvas) =>
      canvas.drawImageRect(_body, _source, _target, _ink);

  void lid(Canvas canvas, double open) {
    if (open >= .84) {
      canvas.drawImageRect(
        _rim,
        _source,
        Rect.fromLTWH(0, (1 - open) * 18, 100, 100),
        _ink,
      );
      return;
    }
    canvas.drawImageRect(
      _lid,
      _source,
      Rect.fromLTWH(0, open * 5, 100, 100 - open * 80),
      _ink,
    );
  }

  void dispose() {
    _body.dispose();
    _lid.dispose();
    _rim.dispose();
  }
}

const _sun = Color(0xffffebaa);
const _gold = Color(0xfff3ae48);
const _copper = Color(0xffb85925);
const _dark = Color(0xff311523);
const _metal = [_sun, _gold, _copper, _sun, _gold];

Path _octagon(double x, double y, double w, double h, double cut) =>
    Path()..addPolygon([
      Offset(x + cut, y),
      Offset(x + w - cut, y),
      Offset(x + w, y + cut),
      Offset(x + w, y + h - cut),
      Offset(x + w - cut, y + h),
      Offset(x + cut, y + h),
      Offset(x, y + h - cut),
      Offset(x, y + cut),
    ], true);

Paint _shade(List<Color> colors, {double top = 12, double bottom = 90}) =>
    Paint()
      ..shader = Gradient.linear(
        Offset(32, top),
        Offset(62, bottom),
        colors,
        List.generate(colors.length, (i) => i / (colors.length - 1)),
      );

void _paintBody(Canvas c) {
  final p = Paint();
  c.save();
  c.translate(50, 88);
  c.scale(1, .24);
  c.drawCircle(
    Offset.zero,
    50,
    p
      ..shader = Gradient.radial(
        Offset.zero,
        50,
        const [Color(0xee090413), Color(0xaa100619), Color(0x00100619)],
        const [0, .65, 1],
      ),
  );
  c.restore();
  c.drawPath(
    _octagon(6, 24, 88, 69, 13),
    _shade(const [_gold, _dark, _copper, _dark]),
  );
  c.drawPath(
    _octagon(7, 31, 86, 60, 12),
    _shade(const [_dark, _copper, Color(0xff53202a)]),
  );
  for (final x in [20.0, 73.0]) {
    c.drawRect(
      Rect.fromLTWH(x, 68, 7, 23),
      _shade(_metal, top: 65, bottom: 91),
    );
    c.drawCircle(
      Offset(x + 3.5, 86),
      1.4,
      p
        ..shader = null
        ..color = _dark,
    );
  }
  c.drawPath(_octagon(5, 18, 90, 65, 12), _shade(_metal));
  c.drawPath(
    _octagon(8, 21, 84, 60, 11),
    _shade(const [_dark, Color(0xff572938), _copper]),
  );
  c.drawPath(
    _octagon(12, 24, 76, 54, 10),
    _shade(const [Color(0xff080717), Color(0xff23152e)]),
  );
  c.drawLine(
    const Offset(21, 79),
    const Offset(79, 79),
    p
      ..color = _gold
      ..strokeWidth = .8,
  );
}

void _paintLid(Canvas c) {
  final p = Paint();
  c.drawPath(_octagon(4, 13, 92, 67, 12), p..color = _dark);
  c.drawPath(
    _octagon(4, 9, 92, 67, 12),
    _shade(const [_sun, _gold, _copper, _dark, _gold]),
  );
  c.drawPath(_octagon(5, 8, 90, 61, 12), _shade(_metal));
  c.drawPath(
    _octagon(8, 11, 84, 55, 10),
    _shade(const [
      Color(0xffffbf64),
      Color(0xffaf5028),
      Color(0xff502033),
    ], bottom: 65),
  );
  c.drawPath(_octagon(11, 15, 78, 48, 9), p..color = const Color(0xff8a3921));
  c.drawPath(
    _octagon(12, 17, 76, 45, 9),
    _shade(const [Color(0xffde8139), Color(0xff84342a), _dark], bottom: 59),
  );
  for (final x in [18.0, 75.0]) {
    c.drawRect(
      Rect.fromLTWH(x - 1, 11, 9, 57),
      p..color = const Color(0x88301224),
    );
    c.drawRect(Rect.fromLTWH(x, 10, 7, 57), _shade(_metal, bottom: 67));
    for (final y in [19.0, 59.0]) {
      c.drawCircle(Offset(x + 3.5, y), 2, p..color = _dark);
      c.drawCircle(Offset(x + 3.2, y - .4), 1.4, p..color = _sun);
    }
  }
  c.drawLine(
    const Offset(16, 9),
    const Offset(84, 9),
    p
      ..strokeWidth = 1.6
      ..color = _sun,
  );
  c.drawLine(const Offset(15, 70), const Offset(85, 70), p..color = _dark);
  c.drawLine(
    const Offset(16, 72),
    const Offset(84, 72),
    p
      ..color = _gold
      ..strokeWidth = .9,
  );
  const center = Offset(50, 44);
  c.save();
  c.translate(50, 44);
  for (var i = 0; i < 12; i++) {
    c.drawPath(
      Path()..addPolygon([
        const Offset(-4, 14),
        Offset(0, i.isEven ? 24 : 19),
        const Offset(4, 14),
      ], true),
      p..color = i.isEven ? _gold : _copper,
    );
    c.rotate(math.pi / 6);
  }
  c.restore();
  c.drawCircle(const Offset(50, 46), 17, p..color = _dark);
  c.drawCircle(center, 17, _shade(_metal, top: 28, bottom: 57));
  c.drawCircle(center, 13, p..color = _dark);
  c.drawCircle(
    center,
    11,
    _shade(const [_sun, _gold, _copper], top: 33, bottom: 55),
  );
  c.drawCircle(const Offset(50, 41), 4, p);
  c.drawPath(
    Path()..addPolygon(const [
      Offset(50, 40),
      Offset(54, 51),
      Offset(46, 51),
    ], true),
    p,
  );
}
