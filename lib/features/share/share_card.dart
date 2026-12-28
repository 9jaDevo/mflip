import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../../engine/boss/boss_definition.dart';
import '../../game/components/boss_hud.dart';
import '../../game/components/vault_art.dart' as game;
import '../../game/themes/stage_theme.dart';
import '../../game/vfx/crypt_effects.dart';
import '../profile/achievements.dart';
import '../profile/seasonal_titles.dart';
import '../profile/vault_art.dart';

enum CardKind { boss, record, achievement, title, profile, browser }

String publicAlias(String? approved, {String? uid}) {
  final name = approved?.trim() ?? '';
  if (name.isEmpty ||
      name.runes.length > 48 ||
      (uid != null && uid.isNotEmpty && name.contains(uid)) ||
      !RegExp(r"^[\p{L}\p{M}0-9 '’-]+$", unicode: true).hasMatch(name) ||
      RegExp(r'[a-zA-Z0-9]{20,}|[0-9]{8,}').hasMatch(name)) {
    return 'VaultHunter';
  }
  return name;
}

bool canonicalChallenge(String url) =>
    RegExp(r'^https://play\.mflipgame\.com/c/[A-Za-z0-9_-]{32}$').hasMatch(url);

class ShareCard {
  ShareCard({
    required this.kind,
    required this.level,
    required this.chapter,
    String? approvedName,
    String? uid,
    this.boss,
    this.score,
    this.stars,
    this.combo,
    this.assisted = false,
    this.achievement,
    this.title,
    Set<String> earned = const {},
    this.url,
  }) : name = publicAlias(approvedName, uid: uid),
       earned = Set.unmodifiable(earned) {
    if (url != null && !canonicalChallenge(url!) ||
        achievement != null && !achievement!.unlocked(earned) ||
        kind == CardKind.title && title == null ||
        kind == CardKind.achievement && achievement == null ||
        kind == CardKind.boss && boss == null) {
      throw ArgumentError('Unavailable card');
    }
  }
  final CardKind kind;
  final String name;
  final int level, chapter;
  final BossDefinition? boss;
  final int? score, stars, combo;
  final bool assisted;
  final VaultBadge? achievement;
  final SeasonalTitle? title;
  final Set<String> earned;
  final String? url;

  String get headline => switch (kind) {
    CardKind.boss => boss!.title,
    CardKind.record => 'New personal best',
    CardKind.achievement => achievement!.label,
    CardKind.title => title!.label,
    CardKind.profile => 'Level $level',
    CardKind.browser => 'Vault cleared',
  };
  String get caption {
    final feat = switch (kind) {
      CardKind.boss => 'I defeated the $headline',
      CardKind.record => 'I scored $score points on Level $level',
      CardKind.achievement => 'I unlocked $headline',
      CardKind.title => 'I earned $headline',
      CardKind.profile => 'I reached $headline',
      CardKind.browser => 'I cleared a 60-second vault challenge',
    };
    return '$feat on mFlip${assisted ? " with assistance" : ""}! ${url == null ? "Play mFlip and test your memory." : "Try a free 60-second browser challenge: $url"}';
  }
}

AchievementProgress _earned(VaultBadge a) =>
    AchievementProgress(a, unlocked: true, current: 1, target: 1);

/// Paint at the final pixel dimensions, independently of the live game surface.
Future<Uint8List> renderCard(ShareCard data, {bool square = false}) async {
  final h = square ? 1080.0 : 1350.0;
  final theme = StageTheme.forChapter(data.chapter);
  final room = paintCrypt(1080, h, theme);
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  game.VaultArt? vault;
  ui.Picture? picture;
  ui.Image? image;
  try {
    final bounds = Rect.fromLTWH(0, 0, 1080, h);
    c.drawImageRect(
      room,
      Rect.fromLTWH(0, 0, room.width.toDouble(), room.height.toDouble()),
      bounds,
      Paint()..filterQuality = FilterQuality.high,
    );
    c.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xb4140d21),
            Color(0x25150924),
            Color(0xf2160e24),
            Color(0xff120e20),
          ],
          stops: [0, .25, .62, 1],
        ).createShader(bounds),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0xffbd9257);
    c.drawRect(bounds.deflate(24), line);
    c.drawRect(bounds.deflate(35), line..strokeWidth = 1);
    void text(
      String value,
      double y,
      double size, {
      double x = 540,
      double width = 938,
      Color color = sun,
      bool serif = false,
      double space = 0,
    }) {
      final p = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: serif ? 'serif' : null,
            color: color,
            fontSize: size,
            letterSpacing: space,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final scale = math.min(1.0, width / math.max(1, p.width));
      c.save();
      c.translate(x, y);
      c.scale(scale);
      p.paint(c, Offset(-p.width / 2, -p.height / 2));
      c.restore();
      p.dispose();
    }

    const white = Color(0xfffff2da);
    const VaultArt.crest(size: 80).paintOn(c, const Offset(111, 98));
    text('mFlip', 94, 61, x: 243, width: 176, serif: true);
    text(
      theme.title.toUpperCase(),
      98,
      26,
      x: 762,
      width: 470,
      space: 5,
      color: theme.accent,
    );
    final y = square ? 277.0 : 346.0;
    final r = square ? 126.0 : 181.0;
    final center = Offset(540, y);
    c.drawCircle(
      center,
      r * 1.8,
      Paint()
        ..shader = ui.Gradient.radial(center, r * 1.8, [
          theme.accent.withValues(alpha: .48),
          Colors.transparent,
        ]),
    );
    for (final radius in [r, r + 13, r + 28]) {
      c.drawCircle(
        center,
        radius,
        line
          ..strokeWidth = radius == r ? 5 : 1.5
          ..color = sun,
      );
    }
    c.save();
    c.translate(540, y);
    for (var i = 0; i < 48; i++) {
      c.drawLine(
        Offset(0, r + 14),
        Offset(0, r + (i % 4 == 0 ? 39 : 24)),
        line..strokeWidth = i % 4 == 0 ? 5 : 2,
      );
      c.rotate(math.pi / 24);
    }
    c.restore();
    if (data.achievement case final a?) {
      VaultArt.badge(_earned(a), size: r * 2).paintOn(c, center);
    } else if (data.kind == CardKind.title) {
      VaultArt.title(data.title!, size: r * 2).paintOn(c, center);
    } else if (data.boss case final boss?) {
      c.save();
      c.translate(540 - r * .91, y - r * .91);
      BossPortrait(boss).paint(c, Size.square(r * 1.82));
      c.restore();
    } else {
      vault = game.VaultArt();
      c.save();
      c.translate(540 - r * .86, y - r * .86);
      c.scale(r * 1.72 / 100);
      vault.body(c);
      vault.lid(c, 0);
      c.restore();
    }
    final category = switch (data.kind) {
      CardKind.boss => 'GUARDIAN DEFEATED   •   LEVEL ${data.level}',
      CardKind.record => 'HIGH SCORE   •   LEVEL ${data.level}',
      CardKind.achievement =>
        '${data.achievement!.rarity.label.toUpperCase()}   •   ACHIEVEMENT UNLOCKED',
      CardKind.title => 'SEASONAL TITLE',
      CardKind.profile => 'PLAYER PROFILE   •   CHAPTER ${data.chapter}',
      CardKind.browser => '60 SECONDS   •   UNRANKED',
    };
    final base = square ? 467.0 : 611.0;
    text(category, base, 29, space: 4, color: jade);
    text(
      data.headline,
      base + (square ? 63 : 80),
      square ? 74 : 90,
      serif: true,
    );
    final detail = data.score != null
        ? '${data.score} ${data.kind == CardKind.browser ? "match points" : "points"}   ·   ${data.combo} pair chain${data.assisted ? "   ·   Assisted" : ""}'
        : '${data.achievement == null ? "" : "+${data.achievement!.rarity.points}   ·   "}${vaultGamerscore(data.earned)} Vault Gamerscore';
    final row = base + (square ? 128 : 163);
    text(detail, row, 38, color: white);
    if (data.stars case final stars?) {
      for (var i = 0; i < stars; i++) {
        final path = Path();
        for (var j = 0; j < 10; j++) {
          final v =
              Offset.fromDirection(
                j * math.pi / 5 - math.pi / 2,
                j.isEven ? 22 : 10,
              ) +
              Offset(540 + (i - (stars - 1) / 2) * 62, row + 50);
          if (j == 0) {
            path.moveTo(v.dx, v.dy);
          } else {
            path.lineTo(v.dx, v.dy);
          }
        }
        c.drawPath(path..close(), Paint()..color = sun);
      }
    }
    final author = row + (data.stars == null ? 53 : 101);
    text(data.name, author, 37, color: jade);
    if (data.title != null && data.kind != CardKind.title) {
      text(data.title!.label, author + 40, 30);
    }
    final badges = allBadges.reversed
        .where((a) => a.rarity.index >= 2 && a.unlocked(data.earned))
        .take(4)
        .toList();
    final floor = h - 268;
    if (badges.isNotEmpty &&
        data.kind != CardKind.browser &&
        !(square && (data.stars != null || data.title != null))) {
      final count = badges.length;
      for (var i = 0; i < count; i++) {
        final x = 540 + (i - (count - 1) / 2) * 234;
        VaultArt.badge(
          _earned(badges[i]),
          size: square ? 48 : 78,
        ).paintOn(c, Offset(x, floor - (square ? 49 : 78)));
        text(
          badges[i].label,
          floor - (square ? 13 : 22),
          23,
          x: x,
          width: 220,
          color: white,
        );
      }
    }
    c.drawLine(
      Offset(76, floor + 12),
      Offset(1004, floor + 12),
      line
        ..color = const Color(0xff987349)
        ..strokeWidth = 2,
    );
    if (data.url case final link?) {
      final qr = QrImage(
        QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M),
      );
      final unit = (211 / (qr.moduleCount + 8)).floor();
      final side = (qr.moduleCount + 8) * unit.toDouble();
      final origin = Offset(70, h - 238);
      c.drawRect(origin & Size.square(side), Paint()..color = Colors.white);
      final ink = Paint()
        ..color = night
        ..isAntiAlias = false;
      for (var j = 0; j < qr.moduleCount; j++) {
        for (var i = 0; i < qr.moduleCount; i++) {
          if (qr.isDark(j, i)) {
            c.drawRect(
              Rect.fromLTWH(
                origin.dx + (i + 4) * unit,
                origin.dy + (j + 4) * unit,
                unit.toDouble(),
                unit.toDouble(),
              ),
              ink,
            );
          }
        }
      }
      text(
        'Play my vault challenge',
        h - 195,
        52,
        x: 642,
        width: 700,
        serif: true,
      );
      text(
        '60 SECONDS    /    PLAY IN YOUR BROWSER',
        h - 138,
        25,
        x: 642,
        width: 700,
        color: jade,
        space: 2,
      );
      text(link, h - 83, 27, x: 642, width: 716, color: white);
    } else {
      text('Can you master the vault?', h - 165, 57, serif: true);
      text('PLAY  mFlip', h - 92, 35, space: 5, color: jade);
    }
    picture = recorder.endRecording();
    image = await picture.toImage(1080, h.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('PNG export failed');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    if (recorder.isRecording) recorder.endRecording().dispose();
    picture?.dispose();
    image?.dispose();
    room.dispose();
    vault?.dispose();
  }
}
