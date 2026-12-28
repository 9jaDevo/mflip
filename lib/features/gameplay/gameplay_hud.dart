import 'package:flutter/material.dart';

import '../../engine/scoring/score_calculator.dart';
import '../../game/mflip_game.dart';

const cryptGold = Color(0xFFF3C580);
const cryptInk = Color(0xFF18101C);
const cryptText = Color(0xFFF9E6D0);
const cryptQuiet = Color(0xFFD8BBAA);

final class GameplayHud extends StatelessWidget {
  const GameplayHud({
    super.key,
    required this.game,
    required this.side,
    required this.level,
    required this.showRun,
    required this.openSettings,
    this.desktop = false,
  });

  final MFlipGame game;
  final bool side, desktop;
  final int level;
  final bool showRun;
  final VoidCallback? openSettings;

  @override
  Widget build(BuildContext context) {
    final run = showRun ? game.run : null;
    final stats = Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Wrap(
        spacing: side ? 10 : 4,
        runSpacing: side ? 10 : 3,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (run?.level.daily == true)
            const _Stat('DAILY', '6×4')
          else
            _Stat('LEVEL', '$level'),
          if (run != null) ...[
            _Stat(
              'MOVES',
              '${run.movesRemaining}',
              primary: true,
              warning: run.movesRemaining <= 2,
            ),
            if (run.timeRemaining != null)
              _Stat(
                'TIME',
                '${game.secondsRemaining}s',
                primary: true,
                warning: game.secondsRemaining <= 10,
              ),
            _Stat('PAIRS', '${run.board.pairsMatched}/${run.board.totalPairs}'),
            if (!desktop)
              _Stat(
                'COMBO',
                '${(ScoreCalculator.pairPoints(run.comboStreak.clamp(1, run.board.totalPairs)) / 100).toStringAsFixed(1)}×',
              ),
          ],
          _Stat('VAULT COINS', '${game.coins}'),
          IconButton(
            tooltip: 'Feedback settings',
            visualDensity: VisualDensity.compact,
            onPressed: openSettings,
            icon: const Icon(Icons.tune_rounded, color: cryptGold),
          ),
        ],
      ),
    );
    return side
        ? SizedBox(
            width: desktop ? 164 : 138,
            child: Center(child: SingleChildScrollView(child: stats)),
          )
        : stats;
  }
}

class _Stat extends StatelessWidget {
  const _Stat(
    this.label,
    this.value, {
    this.primary = false,
    this.warning = false,
  });
  final bool primary, warning;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    excludeSemantics: true,
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: primary ? 6 : 2, vertical: 3),
      decoration: primary
          ? BoxDecoration(
              color: const Color(0xFF32202B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF624137)),
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label == 'VAULT COINS' ? 'COINS' : label,
            style: const TextStyle(
              color: cryptQuiet,
              fontSize: 10,
              letterSpacing: .3,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: warning
                  ? const Color(0xffff947c)
                  : primary || label == 'VAULT COINS'
                  ? cryptGold
                  : cryptText,
              fontSize: primary ? 19 : 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

class AssistBadge extends StatelessWidget {
  const AssistBadge({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'UNRANKED — ASSIST',
    textAlign: TextAlign.center,
    style: TextStyle(
      color: Color(0xFFACEDD2),
      fontSize: 11,
      letterSpacing: 1.25,
      fontWeight: FontWeight.w800,
    ),
  );
}

class DesktopCombo extends StatelessWidget {
  const DesktopCombo(this.game, {super.key});
  final MFlipGame game;
  @override
  Widget build(BuildContext context) {
    final run = game.run;
    if (run == null) return const SizedBox.shrink();
    final multiplier =
        ScoreCalculator.pairPoints(
          run.comboStreak.clamp(1, run.board.totalPairs),
        ) /
        100;
    return _Stat('COMBO', '${multiplier.toStringAsFixed(1)}×');
  }
}
