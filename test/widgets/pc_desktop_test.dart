import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/desktop_panel.dart';
import 'package:mflip/features/gameplay/boss_encounter_fixture.dart';
import 'package:mflip/features/gameplay/gameplay_screen.dart';
import 'package:mflip/features/profile/player_profile.dart';
import 'package:mflip/features/retention/daily_vault_screen.dart';
import 'package:mflip/features/saga_map/saga_map_screen.dart';
import 'package:mflip/features/shop/shop_screen.dart';
import 'package:mflip/game/mflip_game.dart';
import 'package:mflip/services/device_platform.dart';
import 'package:mflip/services/platform_games/platform_games.dart';

final _captureKey = GlobalKey();
final _board = find.byType(GameWidget<MFlipGame>);
final _start = find.byKey(const ValueKey('start-run'));
final _symbols =
    Platform.environment['MFLIP_PC_WIDGET_SYMBOLS']?.split(';') ??
    const <String>[];
final _output = Platform.environment['MFLIP_PC_WIDGET_SHOTS'];

Future<void> capture(WidgetTester tester, String name) async {
  if (_output == null) return;
  await tester.runAsync(() async {
    final boundary =
        _captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage();
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(_output!).create(recursive: true);
      await File(
        '$_output/widget-$name.png',
      ).writeAsBytes(png.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Widget app(Widget child) => RepaintBoundary(
  key: _captureKey,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xff83f2d3),
      fontFamily: _output == null ? null : 'DesktopEvidence',
      fontFamilyFallback: [
        for (final i in _symbols.asMap().keys) 'AndroidSymbols$i',
      ],
    ),
    home: child,
  ),
);

Future<void> flush(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

void main() {
  setUpAll(() async {
    final font = Platform.environment['MFLIP_PC_WIDGET_FONT'];
    if (font != null) {
      for (final family in ['DesktopEvidence', 'serif']) {
        final path = family == 'serif'
            ? Platform.environment['MFLIP_PC_WIDGET_SERIF'] ?? font
            : font;
        final bytes = await File(path).readAsBytes();
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      for (final (index, path) in _symbols.indexed) {
        final bytes = await File(path).readAsBytes();
        await (FontLoader(
          'AndroidSymbols$index',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      final icons = Platform.environment['MFLIP_PC_WIDGET_ICONS'];
      if (icons != null) {
        final bytes = await File(icons).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    }
  });

  testWidgets('HPE is the only PC attribution signal', (tester) async {
    final platform =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('mflip/platform');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      platform.setMockMethodCallHandler(channel, null);
    });
    platform.setMockMethodCallHandler(channel, (_) async => false);
    expect(await DevicePlatform.detect(), DevicePlatform.android);
    platform.setMockMethodCallHandler(channel, (_) async => true);
    expect(await DevicePlatform.detect(), DevicePlatform.pc);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await DevicePlatform.detect(), DevicePlatform.ios);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'Desktop boss, pointer, resize, locked shortcuts, repeats and pause',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(2560, 1440);
      addTearDown(tester.view.reset);
      rootBundle.clear();
      await tester.runAsync(
        () => tester.pumpWidget(
          app(
            GameplayScreen(
              device: DevicePlatform.pc,
              encounterFixture: bossEncounterFixture(10),
            ),
          ),
        ),
      );
      for (var n = 0; n < 80; n++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await flush(tester);
        if (tester.widget<FilledButton>(_start).onPressed != null) break;
      }
      final game = tester.widget<GameWidget<MFlipGame>>(_board).game!;
      game.sound.setMuted(true);
      expect(game.haptics.supportsHaptics, isFalse);
      game.pauseEngine();
      await tester.tap(_start);
      await flush(tester);
      game.update(8);
      await flush(tester);
      final run = game.run!;
      expect(run.phase, GamePhase.awaitingFirstPick);
      expect(find.byKey(const ValueKey('desktop-left-hud')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop-right-hud')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('desktop-left-hud')),
          matching: find.text('Runic Sentinel'),
        ),
        findsOneWidget,
      );
      await capture(tester, 'boss-1440p');
      Offset vaultCenter() {
        final vault = game.vaults.first;
        return tester.getRect(_board).center +
            Offset(
              vault.position.x + vault.size.x / 2,
              vault.position.y + vault.size.y / 2,
            );
      }

      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: tester.getRect(_board).topLeft);
      await mouse.moveTo(vaultCenter());
      game.update(.1);
      await flush(tester);
      expect(game.hoverReady, isTrue);
      expect(game.mouseCursor, SystemMouseCursors.click);
      await capture(tester, 'hover-1440p');
      final beforeHoverMoves = run.movesRemaining;
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('desktop-left-hud'))),
      );
      game.update(.15);
      await flush(tester);
      expect(game.hoverReady, isFalse);
      expect(game.mouseCursor, SystemMouseCursors.basic);
      expect(run.phase, GamePhase.awaitingFirstPick);
      expect(run.movesRemaining, beforeHoverMoves);
      await mouse.moveTo(vaultCenter());
      game.update(.1);
      expect(game.hoverReady, isTrue);
      await mouse.down(vaultCenter());
      await mouse.up();
      expect(run.phase, GamePhase.animatingFlip1);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      expect(run.flashUses, 0);
      game.update(.6);
      await flush(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
      expect(run.flashUses, 1);
      game.update(3);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
      expect(run.flashUses, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Paused'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(run.flashUses, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Paused'), findsNothing);
      tester.view.physicalSize = const Size(1920, 1080);
      await flush(tester);
      await capture(tester, 'gameplay-1080p');
      tester.view.physicalSize = const Size(960, 540);
      await flush(tester);
      expect(find.byKey(const ValueKey('desktop-left-hud')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, 'gameplay-960x540');
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Number keys equip Wildcard and settle each eligible booster once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1920, 1080);
      addTearDown(tester.view.reset);
      final save = SaveSession(null, null);
      save.progress.mergeCampaign(
        highest: 15,
        ranked: const {},
        unranked: const {},
        claims: const {},
        achievements: const {},
      );
      save.progress.grantLocalItem('test:flash', booster: Booster.flash);
      final charges = save.progress.coins;
      await tester.runAsync(
        () => tester.pumpWidget(
          app(GameplayScreen(device: DevicePlatform.pc, saves: save)),
        ),
      );
      for (var n = 0; n < 80; n++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await flush(tester);
        final buttons = tester.widgetList<FilledButton>(_start);
        if (buttons.any((button) => button.onPressed != null)) break;
      }
      expect(find.text('Continue Playing'), findsOneWidget);
      await tester.tap(find.byTooltip('Run options'));
      await tester.pump();
      final equipment = find.byWidgetPredicate(
        (widget) =>
            widget is CheckboxListTile &&
            widget.title is Text &&
            ((widget.title as Text).data?.startsWith('Wildcard') ?? false),
      );
      expect(tester.widget<CheckboxListTile>(equipment).value, false);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit4);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit4);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit4);
      await flush(tester);
      expect(tester.widget<CheckboxListTile>(equipment).value, true);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
      await flush(tester);
      expect(tester.widget<CheckboxListTile>(equipment).value, false);
      expect(save.progress.coins, charges);

      final game = tester.widget<GameWidget<MFlipGame>>(_board).game!;
      game.sound.setMuted(true);
      game.pauseEngine();
      await tester.tap(_start);
      await flush(tester);
      game.update(8);
      final run = game.run!;
      expect(run.phase, GamePhase.awaitingFirstPick);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
      expect(run.board.pairsMatched, 1);
      expect(save.progress.coins, charges - 220);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit3);
      expect(run.shieldActive, true);
      expect(save.progress.coins, charges - 470);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(run.flashUses, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (size, label) in const [
    (Size(2560, 1440), '1440p'),
    (Size(1920, 1080), '1080p'),
    (Size(960, 540), '960x540'),
  ]) {
    testWidgets('Map wheel and desktop feature screens render at $label', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final levels = await tester.runAsync(
        () async => LevelConfig.decodeList(
          await rootBundle.loadString('assets/levels/levels_1_to_20.json'),
        ),
      );
      final save = SaveSession(null, null);
      await tester.pumpWidget(
        app(SagaMapScreen(progress: SessionProgress(), levels: levels!)),
      );
      await flush(tester);
      void verifyWidth(double original) {
        final width = tester.getSize(find.byType(DesktopPanel)).width;
        expect(
          width,
          size.width > 960 ? greaterThan(original * 1.2) : equals(original),
        );
        expect(width, lessThan(size.width));
      }

      verifyWidth(660);
      await capture(tester, 'saga-map-$label');
      final scroller = find.byType(Scrollable).first;
      final offset = tester.state<ScrollableState>(scroller).position;
      final at = offset.pixels;
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(scroller),
          scrollDelta: const Offset(0, 480),
          kind: ui.PointerDeviceKind.mouse,
        ),
      );
      await flush(tester);
      expect(offset.pixels, greaterThan(at));
      await tester.pumpWidget(app(const ShopScreen(coins: 500)));
      await flush(tester);
      expect(find.text('Vault Shop'), findsOneWidget);
      verifyWidth(940);
      expect(find.text('Unavailable'), findsNWidgets(7));
      for (final label in find.text('Unavailable').evaluate()) {
        final paragraph = label.findRenderObject()! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse);
        if (_output != null) {
          expect(paragraph.text.style?.fontFamily, 'DesktopEvidence');
        }
      }
      await capture(tester, 'shop-$label');
      await tester.pumpWidget(
        app(
          PlayerProfile(
            save: save,
            snapshot: () => null,
            account: () => PlatformGamingStatus.unavailable,
            manage: () async {},
            refresh: () async {},
          ),
        ),
      );
      await flush(tester);
      verifyWidth(940);
      await capture(tester, 'profile-$label');
      await tester.tap(find.text('Achievement gallery'));
      await tester.pumpAndSettle();
      verifyWidth(910);
      await capture(tester, 'achievements-$label');
      await tester.tap(find.text('Platinum'));
      await tester.pumpAndSettle();
      expect(find.text('m???'), findsNWidgets(4));
      await capture(tester, 'platinum-$label');
      await tester.pumpWidget(
        app(const DailyVaultScreen(service: null, assist: false)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, 'daily-vault-$label');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
