import 'package:flutter/material.dart';

import '../../engine/boss/boss_definition.dart';
import '../../engine/fsm/game_state_machine.dart';
import '../themes/stage_theme.dart';

class BossHud extends StatelessWidget {
  const BossHud({super.key, required this.run, required this.theme});
  final GameStateMachine run;
  final StageTheme theme;

  @override
  Widget build(BuildContext context) {
    final boss = run.boss!;
    final active = run.phase == GamePhase.bossTurn;
    final defeated = run.board.isCleared;
    final accent = active ? const Color(0xffff6885) : theme.accent;
    return ColoredBox(
      color: theme.ink,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 3, 10, 5),
        child: Row(
          children: [
            CustomPaint(
              size: const Size.square(40),
              painter: BossPortrait(boss),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    boss.title,
                    style: TextStyle(
                      fontFamily: 'serif',
                      color: accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (run.maxBossHp > 0)
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: run.bossHp / run.maxBossHp),
                      duration: const Duration(milliseconds: 180),
                      builder: (context, value, _) => LinearProgressIndicator(
                        borderRadius: BorderRadius.circular(3),
                        minHeight: 4,
                        value: value,
                        color: accent,
                        backgroundColor: const Color(0xff483246),
                        semanticsLabel: 'Guardian HP',
                        semanticsValue: '${run.bossHp} of ${run.maxBossHp}',
                      ),
                    ),
                  Wrap(
                    spacing: 5,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        defeated
                            ? 'Defeated'
                            : active
                            ? 'Vaults shifting'
                            : 'Swap in',
                        style: TextStyle(color: accent, fontSize: 11),
                      ),
                      if (!defeated)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < run.bossInterval; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 3),
                                child: Icon(
                                  Icons.diamond,
                                  size: 9,
                                  color: active || i < run.movesUntilBossSwap
                                      ? accent
                                      : const Color(0xff655469),
                                ),
                              ),
                          ],
                        ),
                      if (run.maxBossHp > 0)
                        Text(
                          '${run.bossHp}/${run.maxBossHp} HP',
                          style: TextStyle(color: accent, fontSize: 11),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Original vector masks drawn at HUD size, independent of Rive assets.
class BossPortrait extends CustomPainter {
  const BossPortrait(this.boss);
  final BossDefinition boss;
  @override
  void paint(Canvas canvas, Size size) {
    final cobalt =
        boss == BossDefinition.cobaltMimic ||
        boss == BossDefinition.obsidianWarden;
    final trim = cobalt ? const Color(0xff80d9ff) : const Color(0xffffca74);
    final armor = cobalt ? const Color(0xff254e91) : const Color(0xff985335);
    final paint = Paint();
    canvas.scale(size.width / 48, size.height / 48);
    void polygon(List<Offset> points, Color color) =>
        canvas.drawPath(Path()..addPolygon(points, true), paint..color = color);
    polygon(const [
      Offset(24, 1),
      Offset(44, 11),
      Offset(46, 32),
      Offset(24, 47),
      Offset(2, 32),
      Offset(4, 11),
    ], trim);
    polygon(const [
      Offset(24, 4),
      Offset(41, 13),
      Offset(43, 31),
      Offset(24, 43),
      Offset(5, 31),
      Offset(7, 13),
    ], const Color(0xff1b1425));
    if (boss.maxHp > 0) {
      polygon(const [
        Offset(9, 27),
        Offset(13, 11),
        Offset(24, 6),
        Offset(35, 11),
        Offset(39, 27),
        Offset(30, 39),
        Offset(18, 39),
      ], armor);
      polygon(const [
        Offset(24, 8),
        Offset(30, 23),
        Offset(24, 33),
        Offset(18, 23),
      ], trim);
      canvas.drawRect(const Rect.fromLTWH(13, 21, 6, 3), paint..color = trim);
      canvas.drawRect(const Rect.fromLTWH(29, 21, 6, 3), paint);
    } else {
      polygon(const [
        Offset(10, 14),
        Offset(37, 14),
        Offset(39, 32),
        Offset(32, 38),
        Offset(15, 38),
        Offset(9, 31),
      ], armor);
      canvas.drawRect(
        const Rect.fromLTWH(10, 25, 28, 6),
        paint..color = const Color(0xff1b1425),
      );
      polygon(const [Offset(12, 25), Offset(19, 25), Offset(15, 30)], trim);
      polygon(const [Offset(28, 25), Offset(35, 25), Offset(32, 30)], trim);
      canvas.drawCircle(const Offset(19, 20), 2.4, paint);
      canvas.drawCircle(const Offset(29, 20), 2.4, paint);
    }
  }

  @override
  bool shouldRepaint(BossPortrait oldDelegate) => boss != oldDelegate.boss;
}
