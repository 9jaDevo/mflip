import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/app.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/features/gameplay/boss_encounter_fixture.dart';
import 'package:mflip/features/gameplay/gameplay_screen.dart';
import 'package:mflip/game/components/vault_box_component.dart';
import 'package:mflip/game/mflip_game.dart';
import 'package:mflip/game/themes/stage_theme.dart';

Finder get _boardWidget => find.byType(GameWidget<MFlipGame>);
Finder get _enter => find.byKey(const ValueKey('start-run'));

Future<MFlipGame> _open(WidgetTester tester, {LevelConfig? encounter}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  rootBundle.clear();
  await tester.runAsync(() async {
    await tester.pumpWidget(
      MaterialApp(home: GameplayScreen(encounterFixture: encounter)),
    );
  });
  for (var attempt = 0; attempt < 35; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final button = tester.widget<FilledButton>(_enter);
    if (button.onPressed != null) break;
  }
  expect(tester.widget<FilledButton>(_enter).onPressed, isNotNull);
  final game = tester.widget<GameWidget<MFlipGame>>(_boardWidget).game!;
  game.sound.setMuted(true);
  game.haptics.enabled = false;
  game.pauseEngine();
  return game;
}

Future<void> _start(
  WidgetTester tester,
  MFlipGame game, {
  bool assist = false,
}) async {
  if (assist) await tester.tap(find.byKey(const ValueKey('assist-toggle')));
  await _flushUi(tester);
  await tester.tap(_enter);
  await _flushUi(tester);
  game.update(.001); // Flush mounts before sending pointer input.
  await _flushUi(tester);
}

Offset _center(WidgetTester tester, VaultBoxComponent vault) {
  final view = tester.getRect(_boardWidget);
  return view.center +
      Offset(
        vault.position.x + vault.size.x / 2,
        vault.position.y + vault.size.y / 2,
      );
}

int _mate(MFlipGame game, int id) => game.run!.board.slots
    .firstWhere(
      (slot) =>
          slot.slotId != id &&
          slot.relicId == game.run!.board.slots[id].relicId,
    )
    .slotId;

void _clear(MFlipGame game) {
  for (
    var pair = 0;
    pair < game.run!.board.totalPairs && game.result == null;
    pair++
  ) {
    final a = game.run!.board.slots
        .firstWhere((slot) => slot.state == SlotState.faceDown)
        .slotId;
    _resolvePicks(game, a, _mate(game, a));
    if (game.run!.phase == GamePhase.bossTurn) game.update(2.1);
  }
  expect(game.result, isNotNull);
}

void _resolvePicks(MFlipGame game, int a, int b) {
  for (final id in [a, b]) {
    if (game.run!.board.slots[id].modifier == SlotModifier.frost) game.pick(id);
    game.pick(id);
    game.update(.18);
  }
}

void main() {
  testWidgets(
    'external route and app focus independently preserve timer and locked cue',
    (tester) async {
      const channel = MethodChannel('mflip/events');
      final messenger = tester.binding.defaultBinaryMessenger;
      String? link;
      messenger.setMockMethodCallHandler(channel, (_) async {
        final value = link;
        link = null;
        return value;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.runAsync(() async {
        await tester.pumpWidget(const ProviderScope(child: MFlipApp()));
      });
      final game = tester.widget<GameWidget<MFlipGame>>(_boardWidget).game!;
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (tester.widget<FilledButton>(_enter).onPressed != null) break;
      }
      await tester.tap(_enter);
      await tester.pump();
      game.update(game.run!.level.peekSec + .1);
      game.pick(0);
      final run = game.run!;
      expect(run.isInputLocked, isTrue);
      final remaining = run.timeRemaining;
      link = 'mflip://event/chapter-launch';
      final delivery = messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('available'),
        ),
        (_) {},
      );
      await tester.pump();
      await delivery;
      await tester.pump(const Duration(seconds: 2));
      expect(run.timeRemaining, remaining);
      expect(run.isInputLocked, isTrue);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      game.update(.2);
      expect(run.phase, GamePhase.awaitingSecondPick);
      expect(run.timeRemaining!, lessThan(remaining!));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('fresh save boots into the guided Level 1 run', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    rootBundle.clear();
    final saves = SaveSession(null, null);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: GameplayScreen(saves: saves)));
    });
    final game = tester.widget<GameWidget<MFlipGame>>(_boardWidget).game!;
    for (var i = 0; i < 50 && game.run == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.run?.level.levelId, 1);
    expect(game.run?.tutorial, true);
    expect(saves.progress.tutorialStarted, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('map opens the shop and returns without starting a run', (
    tester,
  ) async {
    final game = await _open(tester);
    await tester.tap(find.text('Saga Map'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Vault Shop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Restore Purchases'), findsOneWidget);
    expect(find.text('Starter Vault Bundle'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Current level'), findsOneWidget);
    expect(game.run, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'victory opens the map, respects locks and starts the selected level',
    (tester) async {
      final game = await _open(tester);
      await _start(tester, game);
      game.update(game.run!.level.peekSec);
      _clear(game);
      await _flushUi(tester);
      await tester.ensureVisible(find.text('Saga Map'));
      await tester.tap(find.text('Saga Map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('node-3')));
      await tester.pump();
      expect(game.progress.current, 2);
      await tester.tap(find.byKey(const ValueKey('node-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await _start(tester, game);
      expect(game.run!.level.levelId, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'map centres current chapter, rotates, claims once and shows locked previews',
    (tester) async {
      final game = await _open(tester);
      final levels = LevelConfig.decodeList(
        await tester.runAsync(
              () => rootBundle.loadString('assets/levels/levels_1_to_20.json'),
            ) ??
            '',
      );
      for (final l in levels.take(13)) {
        game.progress.complete(l, const LevelWon(3, 3000, 100));
      }
      await tester.tap(find.text('Saga Map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('node-14')).hitTestable(),
        findsOneWidget,
      );
      final chest = find.byKey(const ValueKey('chest-13'));
      final balance = game.coins;
      await tester.tap(chest);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(game.coins, balance + 150);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<TextButton>(chest).onPressed, isNull);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pump();
      await tester.tap(find.byTooltip('Current level'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('node-14')).hitTestable(),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Astral Treasury'));
      await tester.pump();
      expect(find.text('Obsidian Foundry'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'campaign advances through all 20 levels, including Tremor and Warden',
    (tester) async {
      final game = await _open(tester);
      final diagnostics = <int>[];
      game.onReconciled = diagnostics.add;
      for (var n = 1; n <= 20; n++) {
        await tester.ensureVisible(_enter);
        await _start(tester, game);
        final run = game.run!;
        expect(run.level.levelId, n);
        expect(game.stageTheme, StageTheme.forChapter(run.level.chapter));
        game.update(game.run!.level.peekSec);
        var shifts = 0;
        for (var pair = 0; pair < run.board.totalPairs; pair++) {
          final a = run.board.slots
              .firstWhere(
                (s) =>
                    run.board.canReveal(s.slotId) &&
                    run.board.canReveal(_mate(game, s.slotId)),
              )
              .slotId;
          _resolvePicks(game, a, _mate(game, a));
          if (run.phase == GamePhase.bossTurn) {
            shifts++;
            game.update(2.1);
            game.flash();
            game.update(2);
            expect(
              game.vaults.map((v) => v.snapshot),
              orderedEquals(run.board.slots),
            );
          }
        }
        await _flushUi(tester);
        if (n == 7) expect(game.result!.coins, 175);
        if (n == 9) expect(shifts, 1);
        if (n == 20) expect(run.bossHp, 0);
        expect(game.progress.stars(n), 3);
        if (n < 20) {
          await tester.ensureVisible(find.text('Next Level'));
          await tester.tap(find.text('Next Level'));
          await _flushUi(tester);
        }
      }
      expect(find.text('Next Level'), findsOneWidget);
      expect(game.progress.current, 21);
      expect(diagnostics, everyElement(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final level in [5, 10, 15]) {
    testWidgets(
      'boss level $level reconciles through swap, rotation and Flash',
      (tester) async {
        final fixture = bossEncounterFixture(level)!;
        final game = await _open(tester, encounter: fixture);
        final diagnostics = <int>[];
        game.onReconciled = diagnostics.add;
        await _start(tester, game, assist: true);
        expect(find.text(fixture.boss!.name), findsOneWidget);
        game.update(5);
        // Force a mismatch first to exercise the Cobalt frost path.
        final b = game.run!.board.slots.firstWhere(
          (s) => s.relicId != game.run!.board.slots.first.relicId,
        );
        _resolvePicks(game, 0, b.slotId);
        game.update(.55);
        final count = game.run!.board.slots
            .where((slot) => slot.modifier == SlotModifier.frost)
            .length;
        expect(count, level == 15 ? 1 : 0);
        for (var move = 1; move < fixture.boss!.swapEveryMoves; move++) {
          final a = game.run!.board.slots
              .firstWhere((s) => s.state == SlotState.faceDown)
              .slotId;
          _resolvePicks(game, a, _mate(game, a));
        }
        await _flushUi(tester);
        expect(game.run!.phase, GamePhase.bossTurn);
        expect(find.text('Vaults shifting'), findsOneWidget);
        final targets = game.vaults
            .where((v) => v.bossWarningProgress != null)
            .toList();
        expect(targets.length, greaterThanOrEqualTo(2));
        final before = game.run!.board;
        await tester.tapAt(_center(tester, targets.first));
        await tester.pump(const Duration(milliseconds: 60));
        game.flash();
        expect(game.run!.board, same(before));
        final old = targets.first.position.clone();
        game.update(1.8);
        expect(targets.first.position, isNot(old));
        expect(targets.every((vault) => vault.priority > 0), isTrue);
        expect(game.run!.board, same(before));
        tester.view.physicalSize = const Size(844, 390);
        await _flushUi(tester);
        game.update(.3);
        await _flushUi(tester);
        expect(game.run!.phase, GamePhase.awaitingFirstPick);
        expect(game.run!.board, isNot(same(before)));
        final moved = game.run!.board;
        final slots = game.vaults;
        final clean = slots.map((v) => v.position.clone()).toList();
        game.flash();
        game.update(2);
        await _flushUi(tester);
        expect(game.run!.board, same(moved));
        expect(slots.map((v) => v.position), orderedEquals(clean));
        expect(slots.map((v) => v.snapshot), orderedEquals(moved.slots));
        expect(slots.every((vault) => vault.priority == 0), isTrue);
        expect(slots.every((v) => v.bossWarningProgress == null), isTrue);
        expect(diagnostics, isNotEmpty);
        expect(diagnostics, everyElement(0));
        _clear(game);
        await _flushUi(tester);
        expect(find.text('Vault cleared'), findsOneWidget);
        expect(
          game.stageTheme,
          level == 5 ? StageTheme.sunlitCrypt : StageTheme.cobaltCatacombs,
        );
        if (level == 10) {
          expect(game.run!.bossHp, 0);
          expect(find.text('Cobalt Catacombs unlocked'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('side HUD leaves the board clear and ranked rewards show time', (
    tester,
  ) async {
    final game = await _open(tester);
    await _start(tester, game);
    expect(
      tester.getBottomLeft(find.text('MOVES')).dy,
      lessThan(tester.getTopLeft(_boardWidget).dy),
    );
    tester.view.physicalSize = const Size(844, 390);
    await _flushUi(tester);
    expect(
      tester.getTopRight(find.text('MOVES')).dx,
      lessThan(tester.getTopLeft(_boardWidget).dx),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('flash-peek'))).dx,
      greaterThan(tester.getTopRight(_boardWidget).dx),
    );
    game.update(game.run!.level.peekSec);
    _clear(game);
    await _flushUi(tester);
    expect(find.textContaining('Time +'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(3));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('touches cannot carry over from a locked animation', (
    tester,
  ) async {
    final game = await _open(tester);
    await _start(tester, game);
    final first = _center(tester, game.vaults[0]);
    final second = _center(tester, game.vaults[1]);
    final duringPeek = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 60));
    game.update(game.run!.level.peekSec);
    await duringPeek.up();
    expect(game.run!.phase, GamePhase.awaitingFirstPick);

    final held = await tester.startGesture(second);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(first);
    game.update(.18);
    await held.up();
    expect(game.run!.phase, GamePhase.awaitingSecondPick);
    expect(game.run!.movesRemaining, 12);
    await tester.pump(const Duration(milliseconds: 80));
  });

  testWidgets('real pointer taps drive engine cues and update pair/move HUD', (
    tester,
  ) async {
    final game = await _open(tester);
    await _start(tester, game);
    final board = game.run!.board;
    expect(
      game.vaults.every((vault) => vault.visual == VaultVisual.flash),
      isTrue,
    );
    await tester.tapAt(_center(tester, game.vaults.first));
    expect(game.run!.board, same(board));
    game.update(game.run!.level.peekSec);
    await _flushUi(tester);
    expect(game.run!.phase, GamePhase.awaitingFirstPick);
    await tester.tapAt(_center(tester, game.vaults.first));
    expect(game.run!.phase, GamePhase.animatingFlip1);
    expect(game.vaults.first.visual, VaultVisual.opening);
    final one = game.run!.board;
    for (var i = 0; i < 50; i++) {
      game.pick(i % game.vaults.length);
    }
    expect(game.run!.board, same(one));
    game.update(.179);
    expect(game.run!.phase, GamePhase.animatingFlip1);
    game.update(.001);
    expect(game.run!.phase, GamePhase.awaitingSecondPick);
    await tester.tapAt(_center(tester, game.vaults[_mate(game, 0)]));
    game.update(.18);
    await _flushUi(tester);
    expect(game.vaults.first.visual, VaultVisual.matched);
    expect(find.text('1/3'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    game.update(game.run!.level.timerSec.toDouble());
    await _flushUi(tester);
    expect(find.text('The vault is sealed'), findsOneWidget);
    expect(find.text('Time ran out'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));
  });

  testWidgets(
    'mismatch waits for presentation and Flash reconciles after rotation',
    (tester) async {
      final game = await _open(tester);
      await _start(tester, game);
      game.update(game.run!.level.peekSec);
      game.pick(0);
      game.update(.18);
      final wrong = game.run!.board.slots
          .firstWhere(
            (slot) => slot.relicId != game.run!.board.slots.first.relicId,
          )
          .slotId;
      game.pick(wrong);
      game.update(.18);
      expect(game.run!.phase, GamePhase.resolvingPair);
      expect(game.vaults[wrong].visual, VaultVisual.mismatch);
      game.update(.549);
      expect(game.run!.phase, GamePhase.resolvingPair);
      game.update(.001);
      expect(game.vaults[wrong].visual, VaultVisual.closed);

      game.pick(0);
      game.update(.18);
      await _flushUi(tester);
      final snapshot = game.run!.board;
      await tester.tap(find.byKey(const ValueKey('flash-peek')));
      expect(game.run!.phase, GamePhase.flashActive);
      expect(game.vaults[wrong].visual, VaultVisual.flash);
      tester.view.physicalSize = const Size(844, 390);
      await _flushUi(tester);
      expect(
        tester.widget<GameWidget<MFlipGame>>(_boardWidget).game,
        same(game),
      );
      expect(game.run!.board, same(snapshot));
      game.update(2);
      await _flushUi(tester);
      expect(game.run!.phase, GamePhase.awaitingSecondPick);
      expect(game.run!.board, same(snapshot));
      expect(game.vaults[wrong].visual, VaultVisual.closed);
      expect(game.vaults.first.visual, VaultVisual.revealed);
      expect(
        game.vaults.map((vault) => vault.snapshot),
        orderedEquals(snapshot.slots),
      );
    },
  );

  testWidgets('Assist, win summary, Retry, Next Level and disposal', (
    tester,
  ) async {
    final game = await _open(tester);
    await _start(tester, game, assist: true);
    expect(find.text('UNRANKED — ASSIST'), findsOneWidget);
    expect(find.text('TIME'), findsNothing);
    expect(find.text('17'), findsOneWidget);
    game.update(4.99);
    expect(game.run!.phase, GamePhase.initialPeek);
    game.update(.01);
    expect(game.run!.phase, GamePhase.awaitingFirstPick);
    _clear(game);
    await _flushUi(tester);
    expect(find.text('Vault cleared'), findsOneWidget);
    expect(find.textContaining('Time +'), findsNothing);
    expect(find.text('Coins +100'), findsOneWidget);
    expect(find.text('Challenge Friends'), findsNothing);
    expect(game.coins, 600);
    final oldVault = game.vaults.first;
    await tester.tap(find.text('Retry'));
    await _flushUi(tester);
    game.update(5);
    expect(oldVault.isMounted, isFalse);
    _clear(game);
    await _flushUi(tester);
    expect(game.coins, 600);
    await tester.tap(find.text('Next Level'));
    await _flushUi(tester);
    expect(find.text('Level 2 · Match every relic pair'), findsOneWidget);
    await _start(tester, game);
    expect(game.run!.level.levelId, 2);
    expect(game.vaults, hasLength(6));
    await tester.pumpWidget(const SizedBox());
    await _flushUi(tester);
    expect(game.onChanged, isNull);
    expect(game.vaults, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'all five engine-backed boards are clearable through animation handshakes',
    (tester) async {
      final game = await _open(tester);
      const maps = [
        (2, 3, 10, 45),
        (2, 4, 12, 60),
        (3, 4, 16, 75),
        (4, 4, 22, 90),
        (4, 4, 22, 95),
      ];
      for (var level = 0; level < maps.length; level++) {
        final (rows, cols, moves, timer) = maps[level];
        game.startRun(
          LevelConfig(
            levelId: level + 1,
            chapter: 1,
            rows: rows,
            cols: cols,
            moves: moves,
            timerSec: timer,
          ),
          assist: false,
          seed: 41,
        );
        game.update(game.run!.level.peekSec);
        _clear(game);
        expect(game.run!.board.isCleared, isTrue);
        expect(game.result!.stars, 3);
      }
    },
  );
}

Future<void> _flushUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}
