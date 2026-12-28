import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/features/profile/achievement_tracker.dart';
import 'package:mflip/features/profile/achievements.dart';
import 'package:mflip/features/profile/achievements_screen.dart';
import 'package:mflip/features/profile/player_profile.dart';
import 'package:mflip/features/profile/seasonal_title_badge.dart';
import 'package:mflip/features/profile/seasonal_titles.dart';
import 'package:mflip/features/profile/vault_art.dart';
import 'package:mflip/services/platform_games/platform_games.dart';

class _Clock extends TitleClock {
  _Clock(super.serverNow);
  Duration offset = Duration.zero;
  @override
  DateTime get now => serverNow.add(offset);
}

void main() {
  Widget app(Widget child) => MaterialApp(theme: ThemeData.dark(), home: child);

  testWidgets('All 28 earned dies, rarity counts and total score', (
    tester,
  ) async {
    final save = SaveSession(null, null);
    for (final a in Achievement.values) {
      save.progress.unlockAchievement(a.id);
    }
    final list = AchievementTracker(save).progress.toList();
    await tester.pumpWidget(app(AchievementsScreen(list)));
    expect(find.textContaining('1090', findRichText: true), findsOneWidget);
    for (final tier in AchievementRarity.values) {
      await tester.tap(find.text(tier.label));
      await tester.pumpAndSettle();
      final entries = list.where((item) => item.achievement.rarity == tier);
      expect(entries.length, [9, 8, 6, 5][tier.index]);
      for (final item in entries) {
        expect(find.text(item.name), findsOneWidget);
        expect(find.text(item.description!), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Masked art and accessibility reveal only a valid new unlock', (
    tester,
  ) async {
    final save = SaveSession(null, null);
    final tracker = AchievementTracker(save);

    Future<void> platinum() async {
      await tester.pumpWidget(
        app(AchievementsScreen(tracker.progress.toList())),
      );
      await tester.tap(find.text('Platinum'));
      await tester.pumpAndSettle();
    }

    await platinum();
    expect(find.text('m???'), findsNWidgets(4));
    expect(
      tester
          .widgetList<VaultArt>(find.byType(VaultArt))
          .where((a) => a.id == 'mask'),
      hasLength(4),
    );
    for (final item in Achievement.values.where((a) => a.hidden)) {
      for (final secret in [item.label, item.description]) {
        expect(find.textContaining(secret), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(secret))),
          findsNothing,
        );
      }
    }
    save.transactions['achievementEvidence'] = <String, Object?>{'clutch': 1};
    tracker.evaluate();
    await platinum();
    expect(find.text('m???'), findsNWidgets(3));
    expect(find.text(Achievement.oneSecondClutch.label), findsOneWidget);
    expect(find.text(Achievement.oneSecondClutch.description), findsOneWidget);
  });

  testWidgets('Server clock expires titles and humor preference masks jester', (
    tester,
  ) async {
    final clock = _Clock(DateTime.utc(2026, 12, 20));
    final awards = [
      for (final t in SeasonalTitle.values)
        SeasonalAward(
          t,
          clock.now.subtract(
            const Duration(days: 6, hours: 23, minutes: 59, seconds: 59),
          ),
        ),
    ];
    Widget view(bool humor) => app(
      Scaffold(
        body: TitleFlair(clock: clock, awards: awards, humor: humor),
      ),
    );
    await tester.pumpWidget(view(true));
    for (final a in awards) {
      expect(find.text(a.title.label), findsOneWidget);
    }
    await tester.pumpWidget(view(false));
    expect(find.text(SeasonalTitle.clown.label), findsNothing);
    clock.offset = const Duration(seconds: 1);
    await tester.pump(clock.offset);
    expect(find.byType(VaultArt), findsOneWidget);
    expect(find.text(SeasonalTitle.monthlySovereign.label), findsOneWidget);
    clock.offset = const Duration(days: 31);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byType(VaultArt), findsNothing);
  });

  testWidgets(
    'New unlocks celebrate once and synced or reloaded unlocks stay quiet',
    (tester) async {
      final save = SaveSession(null, null);
      final queue = <Achievement>[];
      final tracker = AchievementTracker(save)..onUnlock = queue.add;
      tracker.confirmedActivity(login: 2);
      tracker.confirmedActivity(login: 2);
      expect(queue, [Achievement.dailyReturn]);
      await tester.pumpWidget(app(Scaffold(body: UnlockNotice(queue))));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('mDaily Return'), findsOneWidget);
      expect(find.text('Bronze · +10 Vault Gamerscore'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('mDaily Return'), findsNothing);
      save.progress.mergeCampaign(
        highest: 1,
        ranked: {},
        unranked: {},
        claims: {},
        achievements: {Achievement.flexStarter.id},
      );
      tracker.brandedShareCompleted();
      final restored = SaveSession(
        null,
        MFlipSave.capture(
          save.progress,
          createdAt: DateTime.utc(2026),
          writtenAt: DateTime.utc(2026),
          transactions: save.transactions,
        ),
      );
      AchievementTracker(restored)
        ..onUnlock = queue.add
        ..evaluate();
      expect(queue, isEmpty);
    },
  );

  testWidgets(
    'Offline profile, linked account, progress and small portrait / landscape navigation',
    (tester) async {
      final save = SaveSession(null, null);
      save.transactions['achievementEvidence'] = <String, Object?>{'pairs': 7};
      var status = PlatformGamingStatus.unavailable;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [const Size(320, 640), const Size(720, 320)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          app(
            PlayerProfile(
              save: save,
              snapshot: () => null,
              account: () => status,
              manage: () async {
                save.identity = (uid: 'qa', provider: 'playgames.google.com');
                status = PlatformGamingStatus.linked;
              },
              refresh: () async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (status == PlatformGamingStatus.unavailable) {
          expect(find.text('Local player'), findsOneWidget);
          expect(find.textContaining('Play Games unavailable'), findsOneWidget);
          await tester.ensureVisible(find.text('Account & preferences'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Account & preferences'));
          await tester.pumpAndSettle();
          expect(find.text('Play Games linked'), findsWidgets);
        }
        await tester.ensureVisible(find.text('Achievement gallery'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Achievement gallery'));
        await tester.pumpAndSettle();
        expect(find.text('7 / 25  ·  Locked'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    },
  );
}
