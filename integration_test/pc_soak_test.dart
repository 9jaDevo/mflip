// Standalone profile-mode harness. Follow docs/phase-9.md for the manual input script.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/features/gameplay/boss_encounter_fixture.dart';
import 'package:mflip/features/gameplay/gameplay_screen.dart';
import 'package:mflip/game/mflip_game.dart';
import 'package:mflip/services/device_platform.dart';

const minutes = int.fromEnvironment('MFLIP_SOAK_MINUTES', defaultValue: 20);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = await DevicePlatform.detect();
  runApp(MaterialApp(theme: ThemeData.dark(), home: _Soak(platform)));
}

class _Soak extends StatefulWidget {
  const _Soak(this.platform);
  final DevicePlatform platform;
  @override
  State<_Soak> createState() => _SoakState();
}

class _SoakState extends State<_Soak> {
  static const v2 = bool.fromEnvironment('MFLIP_SOAK_V2');
  final generator = LevelGenerator();
  int level = 10;
  int transitions = 0, reconciliations = 0, mismatches = 0, resizes = 0;
  int? previousVsync;
  MFlipGame? game;
  final clock = Stopwatch();
  final intervals = <int>[], flips = <int>[], swaps = <int>[];
  final seenLevels = <int>{};
  final seenRuns = <GameStateMachine>{};
  final flashByRun = <GameStateMachine, int>{};
  final swapsByRun = <GameStateMachine, int>{};
  Timer? done, samples;
  Size? window;
  bool finished = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(record);
    clock.start();
    done = Timer(const Duration(minutes: minutes), finish);
    samples = Timer.periodic(const Duration(seconds: 15), (_) {
      debugPrint(
        'MFLIP_PC_SOAK_SAMPLE ${jsonEncode({'seconds': clock.elapsed.inSeconds, 'rssBytes': ProcessInfo.currentRss, 'intervals': intervals.length, 'phase': game?.run?.phase.name})}',
      );
    });
  }

  void record(List<FrameTiming> batch) {
    if (finished) return;
    final run = game?.run;
    if (run != null) {
      seenLevels.add(run.level.levelId);
      seenRuns.add(run);
      flashByRun[run] = run.flashUses;
      swapsByRun[run] = run.bossSwaps;
    }
    for (final frame in batch) {
      final start = frame.timestampInMicroseconds(FramePhase.vsyncStart);
      final last = previousVsync;
      previousVsync = start;
      if (last == null || start <= last) continue;
      final interval = start - last;
      intervals.add(interval);
      // Flutter reports timings in batches. Phase labels describe the sampled
      // gameplay state at callback delivery and are approximate.
      if (run?.phase == GamePhase.animatingFlip1 ||
          run?.phase == GamePhase.animatingFlip2) {
        flips.add(interval);
      }
      if (run?.phase == GamePhase.bossTurn) swaps.add(interval);
    }
  }

  Map<String, Object?> summary(List<int> data) {
    if (data.isEmpty) return {'intervals': 0};
    data.sort();
    int percentile(double p) => data[((data.length - 1) * p).ceil()];
    return {
      'intervals': data.length,
      'fps': 1000000 * data.length / data.reduce((a, b) => a + b),
      'medianMs': percentile(.5) / 1000,
      'p95Ms': percentile(.95) / 1000,
    };
  }

  void finish() {
    samples?.cancel();
    final result = {
      'platform': widget.platform.name,
      'seconds': clock.elapsed.inSeconds,
      'overall': summary(intervals),
      'flipSample': summary(flips),
      'swapSample': summary(swaps),
      'rssBytes': ProcessInfo.currentRss,
      'maxRssBytes': ProcessInfo.maxRss,
      'levels': seenLevels.toList(),
      'runs': seenRuns.length,
      'stageChanges': transitions,
      'resizes': resizes,
      'flashUses': flashByRun.values.fold<int>(0, (sum, n) => sum + n),
      'bossSwaps': swapsByRun.values.fold<int>(0, (sum, n) => sum + n),
      'reconciliations': reconciliations,
      'visualMismatches': mismatches,
      'intervalsOverOneSecond': intervals.where((n) => n >= 1000000).length,
    };
    debugPrint('MFLIP_PC_SOAK_RESULT ${jsonEncode(result)}');
    if (mounted) setState(() => finished = true);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(record);
    done?.cancel();
    samples?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (window != null && window != size) resizes++;
    window = size;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'QA Soak · ${widget.platform.name} · ${finished ? 'Capture complete' : '$minutes min'}',
        ),
        actions: [
          for (final id in [
            10,
            15,
            if (v2) ...[250, 500],
          ])
            TextButton(
              onPressed: id == level
                  ? null
                  : () => setState(() {
                      transitions++;
                      level = id;
                      game = null;
                    }),
              child: Text('Level $id'),
            ),
        ],
      ),
      body: GameplayScreen(
        key: ValueKey(level),
        device: widget.platform,
        encounterFixture: v2
            ? generator.resolve(level)
            : bossEncounterFixture(level),
        onGameReadyForInstrumentation: (created) {
          game = created;
          created.onReconciled = (count) {
            reconciliations++;
            mismatches += count;
          };
        },
      ),
    );
  }
}
