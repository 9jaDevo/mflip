import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/gameplay/gameplay_screen.dart';
import 'package:mflip/features/saga_map/saga_map_screen.dart';
import 'package:mflip/game/mflip_game.dart';

void main() {
  testWidgets(
    'bounded chapter navigation at the high ID boundary and jump to current',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      // The current-node animation repeats for as long as the map is open.
      final levels = LevelConfig.decodeList(
        File('assets/levels/levels_1_to_20.json').readAsStringSync(),
      );
      final p = SessionProgress()
        ..mergeCampaign(
          highest: LevelConfig.maxId,
          ranked: {},
          unranked: {},
          claims: {},
          achievements: {},
        );
      await tester.pumpWidget(
        MaterialApp(
          home: SagaMapScreen(progress: p, levels: levels),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('node-2147483647')), findsOneWidget);
      expect(find.byKey(const ValueKey('node-2147483648')), findsNothing);
      await tester.tap(find.byTooltip('Previous chapter'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('node-2147483640')), findsOneWidget);
      await tester.tap(find.byTooltip('Current level'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('node-2147483647')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'practice bypasses empty keys, prevents shortcuts and never settles Heat or inventory',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 540);
      addTearDown(tester.view.reset);
      final save = SaveSession(null, null);
      final p = save.progress
        ..mergeCampaign(
          highest: 100,
          ranked: {},
          unranked: {},
          claims: {},
          achievements: {},
        )
        ..winStreakCount = 3
        ..vaultKeys = 0
        ..keyRegenSince = DateTime.now().toUtc();
      late MFlipGame game;
      await tester.runAsync(
        () => tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: GameplayScreen(
              saves: save,
              onGameReadyForInstrumentation: (g) => game = g,
            ),
          ),
        ),
      );
      final start = find.byKey(const ValueKey('start-run'));
      for (int i = 0; i < 90; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 12)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (tester.widget<FilledButton>(start).onPressed != null) break;
      }
      expect(find.text('Continue Playing'), findsOneWidget);
      await tester.tap(find.byTooltip('Run options'));
      await tester.pump();
      final practice = find.byKey(const ValueKey('adaptive-practice'));
      await tester.ensureVisible(practice);
      await tester.tap(practice);
      await tester.pump();
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pump();
      game.pauseEngine();
      game.update(10);
      final run = game.run!;
      expect(run.practice, isTrue);
      expect(run.ranked, isFalse);
      expect(run.receivedHeatPair, isFalse);
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ]) {
        await tester.sendKeyEvent(key);
      }
      expect(run.boosterUses, 0);
      game.update(600);
      await tester.pump();
      expect(game.result?.loss, isNotNull);
      expect(
        (p.coins, p.vaultKeys, p.winStreakCount, p.current),
        (500, 0, 3, 100),
      );
      expect(save.history.length, 0);
      expect(p.achievements, isNot(contains('m_triple_chain')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
