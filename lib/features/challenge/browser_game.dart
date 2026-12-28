import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../engine/fsm/game_state_machine.dart';
import '../../game/components/vault_art.dart';
import '../../game/mflip_game.dart';
import '../share/preview.dart';
import '../share/share_card.dart';
import 'challenge.dart';

const _gold = Color(0xffffd588), _mint = Color(0xff77ecd1);
const _heading = TextStyle(
  fontFamily: 'serif',
  fontSize: 32,
  fontWeight: FontWeight.bold,
  color: _gold,
);

class BrowserGame extends StatefulWidget {
  const BrowserGame(this.challenge, {super.key, this.onReady});
  final VoidCallback? onReady;
  final WebChallenge challenge;
  @override
  State<BrowserGame> createState() => _BrowserGameState();
}

class _BrowserGameState extends State<BrowserGame> {
  final game = MFlipGame();
  final art = VaultArt();
  WebChallenge get c => widget.challenge;
  bool muted = false;
  @override
  void initState() {
    super.initState();
    var reported = false;
    game.onChanged = () {
      if (game.isReady && !reported) {
        reported = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onReady?.call();
        });
      }
      if (mounted) setState(() {});
    };
  }

  @override
  void dispose() {
    game.onChanged = null;
    art.dispose();
    super.dispose();
  }

  void start() {
    if (game.isReady && (game.run == null || game.result != null)) {
      game.startRun(c.level, assist: false, seed: c.seed);
    }
  }

  Widget install(bool strong) {
    final (device, label, url) = switch (Theme.of(context).platform) {
      TargetPlatform.android => (
        'android',
        'Google Play',
        const String.fromEnvironment('MFLIP_PLAY_URL'),
      ),
      TargetPlatform.iOS => (
        'ios',
        'App Store',
        const String.fromEnvironment('MFLIP_IOS_URL'),
      ),
      TargetPlatform.windows => (
        'windows',
        'Play Games on PC',
        const String.fromEnvironment('MFLIP_PC_URL'),
      ),
      _ => ('', 'Native app', ''),
    };
    final link = installLink(device, url, c.token, practice: c.practice);
    final text = Text(
      link == null ? '$label · Coming soon' : 'Get mFlip on $label',
      textAlign: TextAlign.center,
      style: const TextStyle(color: _gold),
    );
    Future<void> open() async {
      try {
        if (await launchUrl(link!, webOnlyWindowName: '_blank')) return;
      } on Object {
        /* unavailable browser */
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Store unavailable.')));
      }
    }

    if (strong) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(side: const BorderSide(color: _gold)),
        onPressed: link == null ? null : open,
        icon: const Icon(Icons.download_rounded, color: _gold),
        label: text,
      );
    }
    return TextButton(onPressed: link == null ? null : open, child: text);
  }

  Widget score(String label, int value, Color color) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
        Text('$value', style: _heading.copyWith(color: color)),
      ],
    ),
  );

  Widget panel(RunResult? result) {
    final won = result?.loss == null;
    return ColoredBox(
      color: const Color(0x88150914),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 430),
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff432535),
                  Color(0xff1c1324),
                  Color(0xff133538),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xffbb824c), width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'mFlip   •   VAULT CHALLENGE',
                  style: TextStyle(
                    color: _mint,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                if (result == null) ...[
                  CustomPaint(
                    size: const Size.square(115),
                    painter: _Vault(art),
                  ),
                  Text(
                    c.practice ? 'Vault practice' : '${c.name} challenges you',
                    textAlign: TextAlign.center,
                    style: _heading,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Level ${c.level.levelId}  •  ${c.level.boss?.name ?? "Match every pair"}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  if (!c.practice) ...[
                    Text(
                      '${c.points} match points',
                      style: _heading.copyWith(color: _mint, fontSize: 24),
                    ),
                    const Text(
                      'Unverified campaign target',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ] else
                    const Text('Practice only · No referral credit'),
                  const SizedBox(height: 16),
                  const Text(
                    'Memorize the vaults. Find all pairs in 60 seconds before your moves run out.',
                    textAlign: TextAlign.center,
                  ),
                ] else ...[
                  Icon(
                    won
                        ? Icons.emoji_events_rounded
                        : Icons.hourglass_empty_rounded,
                    size: 64,
                    color: _gold,
                  ),
                  Text(
                    won ? 'Challenge won' : 'Challenge lost',
                    style: _heading,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (!c.practice) score(c.name, c.points, _gold),
                      score('You', result.pairPoints, _mint),
                    ],
                  ),
                  if (won && !c.practice)
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CardPreview(
                            card: ShareCard(
                              kind: CardKind.browser,
                              level: c.level.levelId,
                              chapter: c.level.chapter,
                              score: result.pairPoints,
                              combo: game.run!.maxCombo,
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Share card'),
                    ),
                  if (!c.practice)
                    const Text(
                      'Match points only • Unverified reference',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    won
                        ? 'All pairs found · ${game.secondsRemaining}s left'
                        : '${game.run!.board.pairsMatched} of ${game.run!.board.totalPairs} pairs found',
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: game.isReady ? start : null,
                  icon: Icon(
                    result == null ? Icons.play_arrow_rounded : Icons.replay,
                  ),
                  label: Text(
                    result != null
                        ? 'Replay challenge'
                        : game.isReady
                        ? 'Play now · 60s'
                        : 'Preparing vaults…',
                  ),
                ),
                const SizedBox(height: 10),
                if (result != null)
                  install(true)
                else
                  const Text(
                    'No install or sign-in needed',
                    style: TextStyle(color: Colors.white70),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final run = game.run;
    final active = run != null && game.result == null;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                if (active)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.practice
                                    ? 'Vault practice'
                                    : '${c.name} · ${c.points} target',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _gold,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                run.phase == GamePhase.initialPeek
                                    ? 'Remember the pairs'
                                    : '${run.movesRemaining} moves  •  ${run.score} pts',
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${game.secondsRemaining}s',
                          style: _heading.copyWith(color: _mint, fontSize: 26),
                        ),
                        IconButton(
                          tooltip: muted ? 'Enable sound' : 'Mute',
                          onPressed: () {
                            setState(() => muted = !muted);
                            game.sound.setMuted(muted);
                          },
                          icon: Icon(
                            muted ? Icons.volume_off : Icons.volume_up,
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  key: const ValueKey('challenge-board'),
                  child: MouseRegion(
                    onExit: game.endBoardHover,
                    child: GameWidget(game: game),
                  ),
                ),
                if (active) install(false),
              ],
            ),
            if (!active) panel(game.result),
          ],
        ),
      ),
    );
  }
}

class _Vault extends CustomPainter {
  _Vault(this.art);
  final VaultArt art;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    art.body(canvas);
    art.lid(canvas, 0);
  }

  @override
  bool shouldRepaint(_Vault oldDelegate) => false;
}
