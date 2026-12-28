import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/profile/achievement_tracker.dart';
import 'package:mflip/features/profile/achievements.dart';
import 'package:mflip/features/share/share_card.dart';

const win = LevelWon(2, 800, 75);
const record = (
  stars: 3,
  bestScore: 800,
  bestTimeMicros: 10000000,
  ranked: true,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Core stays separate and all 52 unique medals have exact values', () {
    expect(Achievement.values.length, 28);
    expect(vaultGamerscore(Achievement.values.map((a) => a.id).toSet()), 1090);
    expect(allBadges.map((a) => a.id).toSet().length, 52);
    expect(vaultGamerscore(allBadges.map((a) => a.id).toSet()), 2165);
    for (final r in AchievementRarity.values) {
      expect(
        Legacy.values.where((a) => a.rarity == r).length,
        [5, 7, 7, 5][r.index],
      );
    }
  });
  test('every threshold excludes one below, awards once and persists', () {
    for (final badge in Legacy.values) {
      final save = SaveSession(null, null),
          p = save.progress,
          t = AchievementTracker(save);
      final unlocks = <Legacy>[];
      t.onLegacy = unlocks.add;
      void setValue(int value) {
        switch (badge.metric) {
          case LegacyMetric.level:
            p.mergeCampaign(
              highest: badge.target + 1,
              standardV2: {value: record},
              ranked: {},
              unranked: {},
              claims: {},
              achievements: {},
            );
          case LegacyMetric.perfect:
            p.mergeCampaign(
              highest: 100,
              standardV2: {for (int i = 1; i <= value; i++) i: record},
              perfectLevels: {for (int i = 1; i <= value; i++) i},
              ranked: {},
              unranked: {},
              claims: {},
              achievements: {},
            );
          case LegacyMetric.boss:
            p.mergeCampaign(
              highest: 2500,
              standardV2: {for (int i = 1; i <= value; i++) i * 5: record},
              ranked: {},
              unranked: {},
              claims: {},
              achievements: {},
            );
          case LegacyMetric.pairs:
            // Construct exact sums with canonical four- and five-pair boards.
            var five = value % 4;
            var four = (value - five * 5) ~/ 4;
            final records = <int, LevelRecord>{};
            for (int i = 1; four + five > 0; i++) {
              final pairs = LevelGenerator.campaignPairs(i);
              if (pairs == 4 && four > 0) {
                four--;
                records[i] = record;
              }
              if (pairs == 5 && five > 0) {
                five--;
                records[i] = record;
              }
            }
            final other = SaveSession(null, null);
            other.progress.mergeCampaign(
              highest: records.keys.last,
              standardV2: records,
              ranked: {},
              unranked: {},
              claims: {},
              achievements: {},
            );
            expect(other.progress.legacyPairs, value);
            if (value < badge.target) {
              final before = AchievementTracker(other)..evaluateLegacy();
              expect(
                before.save.progress.achievements,
                isNot(contains(badge.id)),
              );
              return;
            }
            CampaignData.capture(other.progress).apply(p);
          case LegacyMetric.days || LegacyMetric.daily:
            p.mergeLegacyStats({badge.metric.name: value});
        }
        t.evaluateLegacy(announce: true);
      }

      setValue(badge.target - 1);
      expect(badge.unlocked(p.achievements), false, reason: badge.id);
      setValue(badge.target);
      t.evaluateLegacy(announce: true);
      expect(unlocks.where((a) => a == badge).length, 1, reason: badge.id);
      final now = DateTime.utc(2026);
      final restored = MFlipSave.decode(
        MFlipSave.capture(p, createdAt: now, writtenAt: now).encode(),
      ).restoreProgress();
      expect(badge.unlocked(restored.achievements), true);
    }
  });
  test('historical clear evidence, sparse high ID and two-device union', () {
    const high = 2147483647;
    final old = CampaignData(
      highest: high,
      ranked: {5: record},
      unranked: {},
      claims: {},
      achievements: {Achievement.firstFlip.id},
    );
    final newer = CampaignData(
      highest: high,
      ranked: {},
      unranked: {},
      standardV2: {5: record, high: record},
      perfectLevels: {high},
      claims: {},
      achievements: {},
    );
    final p = SessionProgress();
    for (final x in [newer, old, newer, old]) {
      CampaignData.fromJson(x.toJson()).apply(p);
    }
    expect(p.legacyPairs, 8 + LevelGenerator.campaignPairs(high));
    expect(p.legacyBosses, 1);
    expect(p.perfectLevels, {high});
    expect(p.achievements, contains(Achievement.firstFlip.id));
    expect(p.stars(5000), 0);
  });
  test(
    'offline simulated campaign, assisted, practice and replay exclusions',
    () {
      final save = SaveSession(null, null),
          p = save.progress,
          gen = LevelGenerator(),
          t = AchievementTracker(save);
      int pairs = 0;
      for (int i = 1; i <= 5000; i++) {
        final level = gen.resolve(i);
        pairs += level.activeSlots ~/ 2;
        p.complete(level, win, ranked: i % 2 != 0);
        final run = GameStateMachine(level, seed: 1, assistMode: i % 2 == 0);
        t.game(run, win, 0);
        if (i < 250) {
          p.complete(level, win, ranked: i % 2 != 0);
          t.game(run, win, 0);
        }
        if ([20, 35, 50, 100, 250, 500, 1000, 2500, 5000].contains(i)) {
          expect(p.legacyPairs, pairs);
          expect(p.legacyBosses, i ~/ 5);
          expect(p.perfectLevels.length, ((i + 1) ~/ 2).clamp(0, 100));
          // ignore: avoid_print
          print(
            'Simulation $i pairs=$pairs bosses=${p.legacyBosses} medals=${t.legacyProgress.where((b) => b.unlocked).length}',
          );
        }
      }
      final practice = gen.generate(5001, practiceBias: 1);
      expect(p.complete(practice, win), 0);
      expect(p.legacyPairs, pairs);
      expect(p.legacyStats, isEmpty);
    },
  );
  test('a later clean win can qualify once after a miss, Flash or Heat', () {
    final save = SaveSession(null, null), tracker = AchievementTracker(save);
    final level = LevelGenerator().resolve(2);
    GameStateMachine start([int heat = 0]) {
      final g = GameStateMachine(level, seed: 41, seedHeat: heat);
      g.onPeekComplete(g.start().whereType<InitialPeekStarted>().single.cue);
      return g;
    }

    final miss = start(), flash = start();
    final slots = miss.board.slots;
    final other = slots.firstWhere((s) => s.relicId != slots.first.relicId);
    miss.onFlip1Complete((miss.tapSlot(0).single as CardRevealed).cue);
    miss.onFlip2Complete(
      (miss.tapSlot(other.slotId).single as CardRevealed).cue,
    );
    expect(miss.misses, 1);
    expect(flash.flashPeek(), isNotEmpty);
    save.progress.mergeCampaign(
      highest: 3,
      standardV2: {2: record},
      ranked: {},
      unranked: {},
      claims: {},
      achievements: {},
    );
    for (final run in [miss, flash, start(2)]) {
      tracker.game(run, win, 0);
      expect(save.progress.perfectLevels, isEmpty);
    }
    tracker.game(start(), win, 0);
    tracker.game(start(), win, 0);
    expect(save.progress.perfectLevels, {2});
  });
  test('earned Legacy PNG and private locked rejection', () async {
    const badge = Legacy.eternalSovereign;
    ShareCard card(Set<String> ids) => ShareCard(
      kind: CardKind.achievement,
      level: 5000,
      chapter: 500,
      achievement: badge,
      earned: ids,
    );
    expect(() => card({}), throwsArgumentError);
    final data = await renderCard(card({badge.id}));
    final codec = await ui.instantiateImageCodec(data);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 1080);
    expect(frame.image.height, 1350);
    frame.image.dispose();
    codec.dispose();
  });
}
