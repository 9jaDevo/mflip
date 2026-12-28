import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'achievements.dart';
import 'seasonal_titles.dart';

const sun = Color(0xffffda88),
    jade = Color(0xff83f2d3),
    night = Color(0xff14101e);

extension Medal on AchievementRarity {
  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
  Color get metal => const [
    Color(0xffffac76),
    Color(0xffc2d8f2),
    sun,
    Color(0xffa3f9fc),
  ][index];
}

extension TitleMetal on SeasonalTitle {
  Color get light => const [
    sun,
    Color(0xff50edff),
    Color(0xffff9949),
    Color(0xffcf9aff),
    Color(0xffe1edff),
  ][index];
}

/// Coordinates in a 32-unit die. Separate contours cut holes in the metal.
/// The masked die never receives an achievement identifier.
const _dies = <Object, String>{
  Legacy.vaultExplorer:
      '16 1 21 11 31 16 21 21 16 31 11 21 1 16 11 11|16 10 21 16 16 22 11 16',
  Legacy.cryptConqueror:
      '2 29 2 12 8 5 24 5 30 12 30 29 22 29 22 15 16 10 10 15 10 29|13 18 16 15 19 18 16 25',
  Legacy.relicMaster:
      '2 13 10 6 16 10 22 6 30 13 16 30|9 13 23 13 16 23|14 3 16 0 18 3 16 6',
  Legacy.dungeonConqueror:
      '1 30 1 7 7 7 7 13 12 13 12 2 20 2 20 13 25 13 25 7 31 7 31 30 21 30 21 21 16 17 11 21 11 30',
  Legacy.vaultLegend:
      '2 26 16 3 30 26|10 22 16 12 22 22|1 28 31 28 31 31 1 31|1 6 6 10 3 15',
  Legacy.immortal:
      '2 8 10 6 22 20 26 19 26 13 23 12 21 14 17 10 22 6 30 9 31 21 23 26 10 12 6 14 6 19 9 20 11 18 15 22 10 26 1 22',
  Legacy.eternalSovereign:
      '1 10 9 14 16 1 23 14 31 10 26 24 6 24|12 17 16 10 20 17 16 22|6 26 26 26 26 30 6 30',
  Legacy.precision:
      '16 2 28 14 16 28 4 14|16 7 23 14 16 22 9 14|13 14 16 11 19 14 16 17',
  Legacy.perfectionist: '2 16 10 16 14 22 27 4 31 7 15 30|3 4 9 4 13 10 8 12',
  Legacy.flawlessLegend:
      '16 0 20 11 32 16 20 21 16 32 12 21 0 16 12 11|16 10 22 16 16 22 10 16|1 1 9 4 4 9|31 1 23 4 28 9',
  Legacy.guardianHunter:
      '16 2 29 7 27 20 16 31 5 20 3 7|16 8 23 11 22 18 16 24 10 18 9 11',
  Legacy.guardianConqueror:
      '2 1 11 8 21 8 30 1 26 17 23 26 16 31 9 26 6 17|8 13 15 16 14 20 9 18|24 13 17 16 18 20 23 18',
  Legacy.guardianNemesis:
      '1 2 10 8 16 2 22 8 31 2 27 14 31 25 21 22 16 31 11 22 1 25 5 14|7 11 14 14 16 21 10 18|25 11 18 14 16 21 22 18',
  Legacy.fortnightWarrior:
      '16 2 27 9 30 19 22 28 10 28 2 19 5 9|14 8 18 8 18 15 24 17 22 21 14 18',
  Legacy.dedicated:
      '2 6 7 6 7 2 11 2 11 6 21 6 21 2 25 2 25 6 30 6 30 29 2 29|6 12 26 12 26 25 6 25|10 18 14 20 21 14 23 16 14 24',
  Legacy.unrelenting:
      '4 2 28 2 28 8 20 16 28 24 28 30 4 30 4 24 12 16 4 8|9 6 23 6 16 13|11 25 16 20 21 25',
  Legacy.eternalLoyalty:
      '16 0 20 7 28 4 25 12 32 16 25 20 28 28 20 25 16 32 12 25 4 28 7 20 0 16 7 12 4 4 12 7|16 7 23 16 16 25 9 16',
  Legacy.dailyDevotee:
      '3 7 29 7 29 26 3 26|6 10 26 10 26 23 6 23|10 16 16 11 22 16 16 22',
  Legacy.dailyVeteran:
      '3 3 29 3 25 17 19 21 19 26 25 26 25 30 7 30 7 26 13 26 13 21 7 17|9 7 23 7 20 14 16 17 12 14',
  Legacy.dailyMaster:
      '0 5 12 10 16 4 20 10 32 5 27 15 21 16 16 29 11 16 5 15|13 13 16 9 19 13 16 21',
  Legacy.dailySovereign:
      '16 1 22 9 31 7 25 21 16 31 7 21 1 7 10 9|16 8 22 15 16 24 10 15|13 15 16 12 19 15 16 19',
  Legacy.relicCollector:
      '4 9 16 2 28 9 28 23 16 30 4 23|8 11 16 7 24 11 16 16|9 15 14 18 14 24 9 21',
  Legacy.relicGuardian:
      '0 9 7 13 12 28 3 21|32 9 25 13 20 28 29 21|16 1 23 11 16 27 9 11',
  Legacy.relicSovereign:
      '16 0 22 10 16 23 10 10|1 5 8 10 11 22 3 17|31 5 24 10 21 22 29 17|4 21 16 26 28 21 24 29 16 32 8 29',
  Achievement.firstFlip:
      '3 8 15 4 15 26 3 29|18 5 29 8 29 29 18 26|20 11 26 16 20 21',
  Achievement.warmup:
      '2 11 10 3 18 11 10 19|14 21 22 13 30 21 22 29|6 11 10 7 14 11 10 15|18 21 22 17 26 21 22 25',
  Achievement.tripleChain:
      '1 22 7 9 13 22 7 27|10 14 16 1 22 14 16 19|19 22 25 9 31 22 25 27',
  Achievement.flashSpark:
      '2 15 12 11 17 1 20 11 30 15 20 19 15 31 12 19|13 15 16 12 19 15 16 18',
  Achievement.mimicSlayer:
      '2 13 6 5 26 5 30 13 23 13 21 19 18 13 14 13 11 19 9 13|3 18 8 18 11 23 15 18 18 18 21 23 24 18 29 18 29 27 3 27',
  Achievement.goldenTouch:
      '16 1 20 10 31 12 23 19 25 30 16 24 7 30 9 19 1 12 12 10|16 10 20 16 16 20 12 16',
  Achievement.keyHunter:
      '2 11 9 3 17 5 20 12 18 16 30 26 26 30 22 26 19 29 16 26 19 23 14 19 6 19|7 11 11 7 15 11 11 15',
  Achievement.flexStarter:
      '4 11 10 11 10 15 8 15 8 25 24 25 24 19 28 19 28 29 4 29|10 21 13 12 20 8 20 2 31 10 20 18 20 13 15 15',
  Achievement.dailyReturn:
      '2 18 4 9 12 3 21 3 28 9 30 17 20 17 25 12 19 8 12 8 7 13 7 18|3 21 29 21 26 25 6 25|10 27 22 27 20 30 12 30',
  Achievement.chainBreaker:
      '1 22 10 13 14 16 10 20 8 18 5 22 10 27 15 22 19 25 11 32|13 7 21 0 31 10 23 18 19 15 24 10 21 6 17 10|3 4 10 8 10 12 4 10|22 21 30 25 29 29 22 25',
  Achievement.frostbite:
      '14 1 18 1 18 6 22 3 24 6 18 11 18 13 28 8 30 12 22 16 30 20 28 24 18 19 18 21 24 26 22 29 18 26 18 31 14 31 14 19 4 24 2 20 10 16 2 12 4 8 14 13',
  Achievement.streakKeeper:
      '2 27 7 13 11 20 16 2 21 20 25 13 30 27|12 26 16 19 20 26',
  Achievement.bossSlayer:
      '3 2 12 9 20 9 29 2 26 23 16 31 6 23|7 13 14 16 14 20 8 18|25 13 18 16 18 20 24 18',
  Achievement.cobaltCrusher:
      '1 12 6 6 11 24 5 22|10 7 16 0 22 7 16 31|21 24 26 6 31 12 27 22',
  Achievement.weekWarrior:
      '3 5 29 5 28 17 16 30 4 17|9 9 23 9 16 22 12 22 17 13 9 13',
  Achievement.relicHoarder:
      '3 12 9 6 23 6 29 12 29 15 3 15|3 17 12 17 12 22 20 22 20 17 29 17 29 27 3 27|14 17 18 17 18 20 14 20',
  Achievement.leagueClimber:
      '3 15 16 3 29 15 25 18 16 10 7 18|3 26 16 14 29 26 25 29 16 21 7 29',
  Achievement.wardenBane:
      '2 7 12 12 16 1 20 12 30 7 25 26 19 30 19 23 13 23 13 30 7 26|7 14 14 17 14 20 8 19|25 14 18 17 18 20 24 19',
  Achievement.chainLegend:
      '1 16 8 5 16 12 24 5 31 16 24 27 16 20 8 27|6 16 9 12 13 16 9 20|19 16 23 12 26 16 23 20',
  Achievement.chapterPerfection:
      '1 11 16 1 31 11|5 13 10 13 10 23 5 23|14 13 18 13 18 23 14 23|22 13 27 13 27 23 22 23|2 25 30 25 30 29 2 29',
  Achievement.rushChampion:
      '0 6 13 11 16 3 19 11 32 6 28 14 21 16 28 17 24 22 19 22 16 30 13 22 8 22 4 17 11 16 4 14',
  Achievement.vaultTycoon:
      '2 13 9 13 9 28 2 28|12 4 20 4 20 28 12 28|23 9 30 9 30 28 23 28',
  Achievement.topContender:
      '2 5 30 5 28 14 20 19 18 19 18 24 24 25 26 29 6 29 8 25 14 24 14 19 4 14|5 8 9 8 11 14 6 12|27 8 23 8 21 14 26 12',
  Achievement.flipChampion:
      '2 25 2 5 11 5 16 14 21 5 30 5 30 25 24 25 24 14 16 28 8 14 8 25',
  Achievement.noCrutches:
      '5 3 13 12 13 16 21 24 24 21 27 24 20 31 17 28 19 26 8 15 5 15|27 3 27 15 23 15 20 18 16 14|4 25 11 18 15 22 8 29',
  Achievement.flawlessVault:
      '1 12 8 4 24 4 31 12 16 30|7 13 14 20 25 9 21 9 14 15 10 11',
  Achievement.oneSecondClutch:
      '4 2 28 2 28 7 19 16 28 25 28 30 4 30 4 25 13 16 4 7|10 7 22 7 16 13|10 26 16 20 22 26',
  Achievement.unshakable: '1 28 10 7 14 14 19 2 31 28|12 24 19 11 24 24 19 20',
  SeasonalTitle.vaultMaster:
      '1 6 10 14 16 2 22 14 31 6 27 23 5 23|6 25 26 25 26 29 6 29|13 17 16 13 19 17 16 21',
  SeasonalTitle.speedDemon: '14 1 26 1 17 12 28 12 7 32 13 18 4 18',
  SeasonalTitle.comboKing:
      '6 27 2 18 8 8 10 15 15 8 14 0 23 8 24 16 29 11 30 21 25 28 18 31 22 24 16 16 12 23 14 31',
  SeasonalTitle.clown:
      '1 16 1 7 9 7 13 14 16 2 23 2 19 14 25 8 31 8 31 17 27 14 25 22 7 22 5 13|7 24 25 24 25 28 7 28',
  SeasonalTitle.monthlySovereign:
      '1 11 8 3 24 3 31 11 16 30|6 11 12 11 16 24|20 11 26 11 16 24|12 9 16 4 20 9',
  'mask':
      '6 9 11 3 22 3 27 9 26 15 18 20 18 22 13 22 13 17 21 12 20 9 13 9 11 12|13 25 19 25 19 30 13 30',
  'crest':
      '1 26 1 10 9 3 16 10 23 3 31 10 31 26 24 26 24 13 19 18 19 28 13 28 13 18 8 13 8 26',
};

final _paths = <Object, Path>{};
Path _die(Object id) => _paths.putIfAbsent(id, () {
  final path = Path()..fillType = PathFillType.evenOdd;
  for (final ring in _dies[id]!.split('|')) {
    final p = ring.split(' ').map(double.parse).toList();
    path.moveTo(p.first, p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    path.close();
  }
  return path;
});

class VaultArt extends StatelessWidget {
  const VaultArt.crest({super.key, this.size = 100})
    : id = 'crest',
      tier = 3,
      metal = sun;
  VaultArt.badge(AchievementProgress item, {super.key, this.size = 76})
    : id = item.description == null ? 'mask' : item.achievement,
      tier = item.achievement.rarity.index,
      metal = item.achievement.rarity.metal;
  VaultArt.title(SeasonalTitle title, {super.key, this.size = 44})
    : id = title,
      tier = 1,
      metal = title.light;
  final Object id;
  final int tier;
  final Color metal;
  final double size;
  void paintOn(Canvas canvas, Offset center) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    _Engraving(id, tier, metal).paint(canvas, Size.square(size));
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(size),
      painter: _Engraving(id, tier, metal),
    ),
  );
}

class _Engraving extends CustomPainter {
  const _Engraving(this.id, this.tier, this.metal);
  final Object id;
  final int tier;
  final Color metal;
  @override
  bool shouldRepaint(_Engraving old) => old.id != id;
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100);
    c.translate(50, 50);
    final brush = Paint();
    final edge = Color.lerp(metal, night, .66)!;
    final bright = Color.lerp(metal, Colors.white, .65)!;
    const box = Rect.fromLTRB(-45, -45, 45, 45);
    final shine = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [metal, bright, metal, edge, metal, bright],
    ).createShader(box);
    Path rim(double radius) {
      final n = [6, 8, 12, 8][tier];
      return Path()..addPolygon([
        for (var i = 0; i < n; i++)
          Offset.fromDirection(
            i * 2 * math.pi / n - math.pi / 2,
            radius * (tier == 3 && i.isOdd ? 0.81 : 1),
          ),
      ], true);
    }

    if (tier >= 2) {
      for (final sign in [-1, 1]) {
        c.save();
        c.scale(sign.toDouble(), 1);
        c.drawPath(
          Path()
            ..moveTo(22, -17)
            ..lineTo(50, -28)
            ..lineTo(43, -10)
            ..lineTo(34, -6)
            ..lineTo(46, -6)
            ..lineTo(36, 8)
            ..lineTo(26, 12)
            ..close(),
          brush..shader = shine,
        );
        c.restore();
      }
    }
    c.drawPath(rim(48), brush..shader = shine);
    c.drawPath(
      rim(42),
      brush
        ..shader = null
        ..color = edge,
    );
    c.drawPath(rim(39), brush..shader = shine);
    c.drawPath(
      rim(37),
      brush
        ..shader = RadialGradient(
          colors: [id == 'crest' ? const Color(0xff187973) : edge, night],
        ).createShader(box),
    );
    for (var i = 0; i <= tier; i++) {
      c.drawCircle(
        Offset((i - tier / 2) * 6, 26),
        1.8,
        brush
          ..shader = null
          ..color = metal,
      );
    }
    c.translate(-21, -22);
    c.scale(1.31);
    c.drawPath(
      _die(id),
      brush
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bright, metal],
        ).createShader(const Rect.fromLTWH(0, 0, 32, 32)),
    );
  }
}
