import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../data/repositories/contracts.dart';
import '../../engine/campaign/level_generator.dart';
import '../../game/components/boss_hud.dart';
import '../../game/mflip_game.dart';

/// Competes with a separate ephemeral session. No inventory, campaign saves,
/// achievements, Heat or wallet callbacks are attached to this game.
class BossTrial extends StatefulWidget {
  const BossTrial({super.key, required this.api, required this.id});
  final BossReplayRepository api;
  final String id;
  @override
  State<BossTrial> createState() => _BossTrialState();
}

class _BossTrialState extends State<BossTrial> {
  final taps = <int>[];
  late final game = MFlipGame()
    ..onChanged = _refresh
    ..onAcceptedPick = taps.add;
  String? ticket, message;
  bool busy = false, submitted = false, queued = false;

  void _refresh() {
    if (queued || !mounted) return;
    queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      queued = false;
      if (!mounted) return;
      setState(() {});
      if (game.result?.loss == null &&
          game.result != null &&
          message == null &&
          !submitted) {
        submitted = true;
        unawaited(_submit());
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _start() async {
    if (busy || ticket != null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      ticket = await widget.api.startBoss(widget.id);
      if (mounted) {
        game.startRun(
          LevelGenerator().resolve(10),
          assist: false,
          runId: ticket!,
        );
      }
    } on Object {
      message = 'Unable to start the ranked run. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = 'Checking your run…';
    });
    try {
      final score = await widget.api.finishBoss(
        widget.id,
        ticket!,
        List.unmodifiable(taps),
      );
      message = 'Verified tournament best · $score';
    } on Object {
      message = 'Verification unavailable. Retry before leaving.';
      submitted = false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    game.onChanged = null;
    game.onAcceptedPick = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = game.run;
    return Scaffold(
      appBar: AppBar(title: const Text('Runic Sentinel')),
      body: SafeArea(
        child: Column(
          children: [
            if (run != null) ...[
              BossHud(run: run, theme: game.stageTheme),
              Text(
                '${run.movesRemaining} moves   ·   ${game.secondsRemaining}s',
              ),
            ],
            // Keep the same Flame host when the HUD is inserted above it.
            Expanded(
              key: const ValueKey('ranked-board'),
              child: GameWidget<MFlipGame>(game: game),
            ),
            if (message != null) Text(message!, textAlign: TextAlign.center),
            if (ticket == null)
              FilledButton(
                onPressed: game.isReady && !busy ? _start : null,
                child: const Text('Start ranked run'),
              ),
            if (game.result?.loss != null)
              const Text('Run ended. Return to the cup to try again.'),
            if (game.result != null &&
                game.result!.loss == null &&
                !submitted &&
                !busy)
              OutlinedButton(
                onPressed: () {
                  submitted = true;
                  unawaited(_submit());
                },
                child: const Text('Retry verification'),
              ),
          ],
        ),
      ),
    );
  }
}
