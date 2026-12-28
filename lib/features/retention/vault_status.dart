import 'dart:async';

import 'package:flutter/material.dart';

import '../../engine/fsm/game_state_machine.dart';
import '../../engine/models/vault_slot.dart';
import '../../engine/progression/session_progress.dart';
import '../../engine/retention/retention_rules.dart';
import '../../game/mflip_game.dart';
import '../shop/shop_art.dart';

class VaultStatus extends StatefulWidget {
  const VaultStatus(
    this.progress, {
    super.key,
    required this.expiry,
    required this.daily,
    required this.refill,
    this.loginLabel = false,
    this.compact = false,
  });
  final SessionProgress progress;
  final DateTime? Function() expiry;
  final VoidCallback daily, refill;
  final bool compact, loginLabel;
  @override
  State<VaultStatus> createState() => _VaultStatusState();
}

class _VaultStatusState extends State<VaultStatus> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progress;
    final now = DateTime.now();
    final expiry = widget.expiry()?.toLocal();
    final unlimited = expiry != null && expiry.isAfter(now);
    final clock = refillElapsedKeys(
      p.vaultKeys,
      p.keyCapacity,
      p.keyRegenSince,
      now.toUtc(),
    );
    final left = (clock.since?.add(keyInterval).difference(now).inSeconds ?? 0)
        .clamp(0, 1500);
    String two(int n) => n.toString().padLeft(2, '0');
    final details = unlimited
        ? 'Until ${expiry.day}/${expiry.month} ${two(expiry.hour)}:${two(expiry.minute)}'
        : clock.keys == p.keyCapacity
        ? 'Full'
        : '+1 in ${two(left ~/ 60)}:${two(left % 60)}';
    final tier = p.winStreakCount.clamp(0, 3);
    final benefit = const [
      'Win on your first try to build Heat',
      '+0.5s peek',
      '+1s peek · 1 auto-pair',
      '+1.5s peek · 1 auto-pair · 1 free Boss Shield',
    ][tier];
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xff251826),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bronze),
      ),
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                flex: 4,
                child: InkWell(
                  onTap: !unlimited && clock.keys == 0 ? widget.refill : null,
                  child: SizedBox(
                    height: 50,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FittedBox(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.key_rounded,
                                color: gold,
                                size: 20,
                              ),
                              Text(
                                ' ${clock.keys}/${p.keyCapacity}${unlimited
                                    ? " ∞"
                                    : p.keyCapacity == 7
                                    ? " Pass"
                                    : ""}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: gold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FittedBox(
                          child: Text(
                            clock.keys == 0 && !unlimited
                                ? 'Refill · $details'
                                : details,
                            style: const TextStyle(fontSize: 11, color: jade),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: Text('Vault Heat · $tier/3'),
                      content: Text(
                        '$benefit\n\nA loss or leaving an attempt resets Heat. Wins never use keys.',
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      FittedBox(
                        child: Row(
                          children: [
                            for (int i = 1; i <= 3; i++)
                              Icon(
                                Icons.local_fire_department_rounded,
                                color: i <= tier
                                    ? const Color(0xffff983b)
                                    : const Color(0xff80616a),
                                size: 21,
                              ),
                          ],
                        ),
                      ),
                      Text(
                        'Heat $tier/3',
                        style: const TextStyle(fontSize: 12, color: gold),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: TextButton(
                  onPressed: widget.daily,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: jade,
                  ),
                  child: FittedBox(
                    child: Column(
                      children: [
                        const Icon(Icons.card_giftcard),
                        Text(
                          widget.loginLabel ? 'Login rewards' : 'Daily Vault',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!widget.compact) ...[
            Text(
              benefit,
              textAlign: TextAlign.center,
              style: const TextStyle(color: gold, fontSize: 12),
            ),
            const Text(
              'Wins never use keys',
              style: TextStyle(color: jade, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class BoosterBar extends StatelessWidget {
  const BoosterBar(this.game, this.use, {super.key, required this.side});
  final MFlipGame game;
  final ValueChanged<Booster> use;
  final bool side;
  @override
  Widget build(BuildContext context) {
    final run = game.run!;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 3,
      runSpacing: 3,
      children: [
        for (final b in Booster.values)
          Builder(
            builder: (_) {
              final owned = game.progress.boosterCount(b);
              final free = b == Booster.bossShield && run.freeShield;
              final locked = run.level.levelId < b.unlock && !free;
              final price = free
                  ? 0
                  : b == Booster.flash
                  ? game.flashPrice ?? 0
                  : b.coins;
              final active = switch (b) {
                Booster.bossShield => run.shieldActive,
                Booster.wildcard => run.board.slots.any(
                  (s) => s.modifier == SlotModifier.wildcard,
                ),
                Booster.flash => run.phase == GamePhase.flashActive,
                _ => false,
              };
              final enabled =
                  !locked &&
                  !run.isInputLocked &&
                  (owned > 0 || price <= game.coins) &&
                  switch (b) {
                    Booster.flash => true,
                    Booster.magnet => run.canMagnet,
                    Booster.bossShield => run.canShield,
                    _ => false,
                  };
              final caption = locked
                  ? 'Lv ${b.unlock}'
                  : active
                  ? 'Active'
                  : price == 0 && owned == 0
                  ? 'Free'
                  : owned > 0
                  ? '×$owned'
                  : '● $price';
              final reason = locked
                  ? 'Unlocks at level ${b.unlock}'
                  : switch (b) {
                      Booster.wildcard => 'Equip before play',
                      Booster.extraMoves => 'Use after a loss',
                      Booster.bossShield => 'Boss encounters only',
                      _ => 'Use during a pick',
                    };
              final color = active
                  ? gold
                  : enabled
                  ? jade
                  : const Color(0xffbc9e96);
              return Tooltip(
                message:
                    '${b.label} · $owned owned · $price local coins\n$reason',
                child: Material(
                  color: enabled ? const Color(0xff173638) : ink,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    key: b == Booster.flash
                        ? const ValueKey('flash-peek')
                        : null,
                    onTap: enabled ? () => use(b) : null,
                    child: Container(
                      width: 49,
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: active || enabled
                              ? color
                              : const Color(0xff66403a),
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CustomPaint(
                            size: const Size.square(25),
                            painter: _Sigil(b, color),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              const [
                                'Flash',
                                'Moves',
                                'Magnet',
                                'Shield',
                                'Wild',
                              ][b.index],
                              style: TextStyle(
                                color: color,
                                fontSize: 10,
                                height: 1.1,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              caption,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.2,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Sigil extends CustomPainter {
  const _Sigil(this.type, this.color);
  final Booster type;
  final Color color;
  @override
  bool shouldRepaint(_Sigil old) => old.type != type || old.color != color;
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final path = Path();
    switch (type) {
      case Booster.flash:
        c.drawOval(const Rect.fromLTWH(2, 6, 21, 13), p);
        path.moveTo(15, 1);
        path.lineTo(7, 14);
        path.lineTo(12, 14);
        path.lineTo(10, 24);
        path.lineTo(18, 10);
        path.lineTo(13, 10);
      case Booster.extraMoves:
        c.drawCircle(const Offset(12, 12), 10, p);
        c.drawLine(const Offset(7, 12), const Offset(17, 12), p);
        c.drawLine(const Offset(12, 7), const Offset(12, 17), p);
        return;
      case Booster.magnet:
        path.moveTo(5, 5);
        path.lineTo(5, 14);
        path.cubicTo(5, 24, 20, 24, 20, 14);
        path.lineTo(20, 5);
        c.drawPath(path, p..strokeWidth = 5);
        c.drawLine(const Offset(5, 4), const Offset(5, 6), p..color = gold);
        c.drawLine(const Offset(20, 4), const Offset(20, 6), p);
        return;
      case Booster.bossShield:
        c.drawPath(
          Path()
            ..moveTo(2, 5)
            ..lineTo(12, 2)
            ..lineTo(22, 5)
            ..quadraticBezierTo(22, 18, 12, 23)
            ..quadraticBezierTo(2, 18, 2, 5),
          p,
        );
        path.moveTo(12, 6);
        path.lineTo(16, 11);
        path.lineTo(12, 18);
        path.lineTo(8, 11);
      case Booster.wildcard:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 2, 17, 21),
            const Radius.circular(3),
          ),
          p,
        );
        path.moveTo(12, 4);
        path.lineTo(14, 10);
        path.lineTo(20, 12);
        path.lineTo(14, 14);
        path.lineTo(12, 21);
        path.lineTo(10, 14);
        path.lineTo(5, 12);
        path.lineTo(10, 10);
    }
    c.drawPath(
      path..close(),
      p
        ..style = PaintingStyle.fill
        ..color = gold,
    );
  }
}
