import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/engine/boss/boss_definition.dart';
import 'package:mflip/features/profile/achievement_tracker.dart';
import 'package:mflip/features/profile/achievements.dart';
import 'package:mflip/features/profile/seasonal_titles.dart';
import 'package:mflip/features/share/preview.dart';
import 'package:mflip/features/share/share_card.dart';

void main() {
  test('public aliases and locked badge privacy', () {
    for (final s in [
      'someone@example.org',
      'privateUID',
      'abc1234567890',
      'Bearer a.b.c',
      '\u202eFake',
    ]) {
      expect(publicAlias(s, uid: 'privateUID'), 'VaultHunter');
    }
    expect(publicAlias('The Golden Keeper'), 'The Golden Keeper');
    expect(
      () => ShareCard(
        kind: CardKind.achievement,
        level: 4,
        chapter: 1,
        achievement: Achievement.unshakable,
      ),
      throwsArgumentError,
    );
    expect(canonicalChallenge('https://play.mflipgame.com/r/M7K9P2'), isFalse);
    expect(
      canonicalChallenge('https://play.mflipgame.com/c/invalid?uid=123'),
      isFalse,
    );
    expect(Achievement.values, hasLength(28));
    expect(vaultGamerscore(Achievement.values.map((a) => a.id).toSet()), 1090);
  });
  test('assistance disclosed and canonical link kept intact', () {
    final assist = ShareCard(
      kind: CardKind.boss,
      level: 10,
      chapter: 1,
      boss: BossDefinition.runicSentinel,
      assisted: true,
    );
    expect(assist.caption, contains('with assistance'));
    const link =
        'https://play.mflipgame.com/c/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    final card = ShareCard(
      kind: CardKind.record,
      level: 2147483647,
      chapter: 214748365,
      score: 1800,
      url: link,
    );
    expect(card.caption, endsWith(link));
    expect(card.caption, contains('2147483647'));
  });
  testWidgets('PNG dimensions, encoding and long names in both layouts', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final square in [false, true]) {
        final bytes = await renderCard(
          ShareCard(
            kind: CardKind.achievement,
            achievement: Achievement.oneSecondClutch,
            earned: {Achievement.oneSecondClutch.id},
            chapter: 214748365,
            level: 2147483647,
            title: SeasonalTitle.vaultMaster,
            approvedName: 'Nefertari the Fearless Keeper of Ancient Vaults',
          ),
          square: square,
        );
        expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 1080);
        expect(frame.image.height, square ? 1080 : 1350);
        frame.image.dispose();
        codec.dispose();
      }
    });
  });
  testWidgets(
    'only a completed handoff earns mFlex, stale sessions lose preview',
    (tester) async {
      final save = SaveSession(null, null);
      final tracker = AchievementTracker(save);
      var unlocks = 0;
      tracker.onUnlock = (_) => unlocks++;
      var result = 'cancelled', valid = true;
      const channel = MethodChannel('mflip/cards');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => result);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        MaterialApp(
          home: CardPreview(
            card: ShareCard(kind: CardKind.profile, chapter: 1, level: 1),
            valid: () => valid,
            handoff: () async => tracker.brandedShareCompleted(),
          ),
        ),
      );
      for (var i = 0; i < 100 && find.byType(Image).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(Image), findsOneWidget);
      expect(unlocks, 0);
      for (final outcome in [
        'cancelled',
        'failed',
        'unavailable',
        'completed',
        'handoff',
        'handoff',
      ]) {
        result = outcome;
        await tester.ensureVisible(find.text('Share PNG'));
        await tester.tap(find.text('Share PNG'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(unlocks, outcome == 'handoff' ? 1 : 0);
      }
      expect(vaultGamerscore(save.progress.achievements), 10);
      expect(save.progress.achievements, contains(Achievement.flexStarter.id));
      valid = false;
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Image), findsNothing);
      expect(find.text('Share PNG'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
