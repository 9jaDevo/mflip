import 'dart:io';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/features/challenge/browser_game.dart';
import 'package:mflip/features/challenge/challenge.dart';
import 'package:mflip/features/challenge/share_challenge.dart';
import 'package:mflip/game/mflip_game.dart';

void main() {
  final levels = LevelConfig.decodeList(
    File('assets/levels/levels_1_to_20.json').readAsStringSync(),
  );
  final token = 'x' * 32;
  Map<String, dynamic> payload(LevelConfig level) => {
    'name': 'Amara',
    'points': 350,
    'token': token,
    'version': 1,
    'seed': 41,
    'config': {...level.toJson(), 'timerSec': 60},
  };

  test('the same seed reconstructs every campaign layout with a 60s clock', () {
    for (final level in levels) {
      final challenge = WebChallenge.fromJson(payload(level));
      final native = GameStateMachine(level, seed: 41);
      final web = GameStateMachine(challenge.level, seed: challenge.seed);
      expect(web.timeRemaining, const Duration(seconds: 60));
      expect(web.level.bossId, level.bossId);
      expect(web.level.tremor, level.tremor);
      expect(
        web.board.slots.map((s) => (s.slotId, s.relicId, s.modifier)),
        native.board.slots.map((s) => (s.slotId, s.relicId, s.modifier)),
      );
    }
    expect(
      () => WebChallenge.fromJson({...payload(levels.first), 'version': 2}),
      throwsFormatException,
    );
  });
  test(
    'configured stores only, with escaped social copy and attributed Play links',
    () {
      const url = 'https://play.mflipgame.com/c/example';
      expect(shareUri(false, url, 'A & B').queryParameters['text'], 'A & B');
      expect(
        shareUri(true, url, 'A & B').queryParameters['text'],
        'A & B $url',
      );
      for (final bad in [
        '',
        'javascript:alert(1)',
        'https://play.google.com.bad.org/store/apps/details?id=com.mflip.game',
      ]) {
        expect(installLink('android', bad, token), isNull);
      }
      final link = installLink(
        'android',
        'https://play.google.com/store/apps/details?id=com.mflip.game',
        token,
      )!;
      expect(
        Uri.splitQueryString(link.queryParameters['referrer']!)['ref'],
        token,
      );
      expect(
        installLink(
          'ios',
          'https://apps.apple.com/app/id123',
          token,
        )!.queryParameters['ref'],
        token,
      );
      expect(
        installLink(
          'windows',
          'https://play.google.com/googleplaygames',
          token,
        )!.queryParameters['ref'],
        token,
      );
    },
  );

  testWidgets(
    'portrait play, landscape resize, timeout, replay and exact board clear keep one game',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: BrowserGame(WebChallenge.fromJson(payload(levels.first))),
          ),
        );
      });
      final finder = find.byType(GameWidget<MFlipGame>);
      final game = tester.widget<GameWidget<MFlipGame>>(finder).game!;
      for (var i = 0; i < 50 && !game.isReady; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump();
      game.sound.setMuted(true);
      game.pauseEngine();
      await tester.tap(find.text('Play now · 60s'));
      await tester.pump();
      game.update(.01);
      expect(game.isReady, isTrue);
      tester.view.physicalSize = const Size(960, 540);
      await tester.pump();
      expect(tester.widget<GameWidget<MFlipGame>>(finder).game, same(game));
      game.update(64);
      await tester.pump();
      expect(find.text('Challenge lost'), findsOneWidget);
      await tester.ensureVisible(find.text('Replay challenge'));
      await tester.tap(find.text('Replay challenge'));
      await tester.pump();
      game.update(3.1);
      for (final slot in [0, 1, 2, 5, 3, 4]) {
        game.pick(slot);
        game.update(.25);
      }
      await tester.pump();
      expect(find.text('Challenge won'), findsOneWidget);
      expect(find.text('450'), findsOneWidget);
      expect(find.textContaining('Coming soon'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
