import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/repositories/contracts.dart';
import 'package:mflip/data/repositories/memory.dart';
import 'package:mflip/features/sponsors/boss_trial.dart';
import 'package:mflip/features/sponsors/sponsor_banner.dart';
import 'package:mflip/features/sponsors/sponsor_experience.dart';
import 'package:mflip/game/mflip_game.dart';
import 'package:mflip/services/telemetry.dart';

import '../../server/wallet/boss_replay.dart';

class _TrialApi implements BossReplayRepository {
  @override
  bool isBoss(String id) => true;
  @override
  Future<String> startBoss(String id) async => 'trial-ticket';
  @override
  Future<int> finishBoss(String id, String ticket, List<int> taps) =>
      throw StateError('Unexpected submission');
}

void main() {
  testWidgets('ranked HUD insertion preserves the mounted Sentinel board', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BossTrial(api: _TrialApi(), id: 'cup'),
      ),
    );
    final board = find.byType(GameWidget<MFlipGame>);
    final host = tester.element(board);
    final game = tester.widget<GameWidget<MFlipGame>>(board).game!;
    for (var i = 0; i < 50 && !game.isReady; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
      isTrue,
    );
    game.sound.setMuted(true);
    await tester.tap(find.text('Start ranked run'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.element(board), same(host));
    expect(game.isReady, isTrue);
    expect(game.run, isNotNull);
    expect(game.vaults, hasLength(8));
    expect(game.run!.ranked, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'server replays canonical v2 Sentinel and rejects incomplete, locked or impossibly quick input',
    () {
      const picks = [0, 2, 1, 6, 3, 5, 4, 7];
      expect(replayBoss(picks, 35000), {
        'score': 2740,
        'stars': 3,
        'bossMs': 31000,
        'maxCombo': 4,
        'maxMisses': 0,
      });
      for (final bad in [
        [0, 0],
        [0, 2],
        [...picks, 1],
      ]) {
        expect(() => replayBoss(bad, 35000), throwsFormatException);
      }
      expect(() => replayBoss(picks, 4050), throwsFormatException);
    },
  );
  testWidgets(
    'a visible approved banner counts once with consent and withdraws on revocation',
    (tester) async {
      final now = DateTime.utc(2027);
      final repo = MemoryServices(() => now);
      const id = '12345678-1234-1234-1234-123456789012';
      repo.inventory = [
        SponsorPlacement(
          id: id,
          slot: SponsorSlot.theme,
          business: 'Library',
          message: 'Read together',
          starts: now,
          ends: now.add(const Duration(hours: 1)),
        ),
      ];
      final events = <String>[];
      final telemetry = Telemetry((event, params) async {
        events.add(event);
      });
      final service = SponsorExperience(repo, telemetry: telemetry);
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(Colors.amber, BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(48, 48);
        repo.artwork[id] = (await image.toByteData(
          format: ui.ImageByteFormat.png,
        ))!.buffer.asUint8List();
        image.dispose();
        picture.dispose();
        await service.refresh();
      });
      Widget banner() => MaterialApp(
        home: Scaffold(
          body: Center(
            child: SponsorBanner(
              experience: service,
              slot: SponsorSlot.theme,
              chapter: 1,
            ),
          ),
        ),
      );
      await tester.pumpWidget(banner());
      expect(find.text('Sponsored'), findsOneWidget);
      expect(events, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      telemetry.consent = true;
      await service.refresh();
      await tester.pumpWidget(banner());
      await tester.pumpWidget(banner());
      await tester.pump();
      expect(events, ['sponsor_impression']);
      expect(repo.metricCount, 1);
      repo.inventory = [];
      await service.refresh();
      await tester.pump();
      expect(find.text('Sponsored'), findsNothing);
      repo.available = false;
      await service.refresh();
      await tester.pump();
      expect(events, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      service.dispose();
    },
  );
}
