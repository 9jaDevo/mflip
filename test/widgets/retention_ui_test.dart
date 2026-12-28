import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/retention/daily_vault_screen.dart';
import 'package:mflip/features/retention/vault_status.dart';
import 'package:mflip/services/monetization/admob_service.dart';
import 'package:mflip/services/monetization/contracts.dart';
import 'package:mflip/services/monetization/monetization_session.dart';
import 'package:mflip/services/monetization/wallet_client.dart';
import 'package:mflip/services/notifications/native_reminders.dart';
import 'package:mflip/services/notifications/retention_notifications.dart';

class _Server implements WalletGateway, RetentionGateway, CompetitionGateway {
  bool claimed = false, spun = false;
  int calls = 0;
  @override
  Future<RetentionStatus> status(String uid) async => RetentionStatus({
    'date': '2026-12-21',
    'claimed': claimed,
    'player': 'myhash',
    'serverNow': 10000,
    'titles': [
      {'id': 'speedDemon', 'awardedAt': 0, 'expiresAt': 604800000},
    ],
    'tier': 'gold',
    'streak': 7,
    if (spun) 'free': {'coins': 150},
  });
  @override
  Future<WalletView> action(String uid, WalletAction action, String id) async {
    calls++;
    if (action == WalletAction.dailyLogin) claimed = true;
    if (action == WalletAction.freeSpin) spun = true;
    return WalletView.fromJson({
      'revision': calls,
      'paidCoins': 0,
      'promoCoins': 0,
      'keys': 5,
      'maxKeys': 5,
      'boosters': <String, Object?>{},
      'suppressForcedAds': false,
      'goldVault': false,
    });
  }

  @override
  Future<List<Standing>> leaderboard(
    String uid,
    LeaderboardCategory category,
  ) async => category == LeaderboardCategory.friends
      ? []
      : [(player: 'myhash', score: 900, elapsedMs: 24000, titles: const [])];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'native reminder replacement uses stable keys and cancels both when disabled',
    (tester) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativeReminders.channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativeReminders.channel, null),
      );
      final scheduler = NativeReminders();
      final now = DateTime(2026, 12, 21, 20);
      await scheduleRetentionReminders(
        scheduler,
        unlockedLevel: 3,
        consent: true,
        now: now,
        keysFullUtc: now.add(const Duration(minutes: 25)).toUtc(),
        streakReminder: DateTime(2026, 12, 21, 23),
      );
      expect(calls.single.method, 'replace');
      expect(calls.single.arguments, {
        'keysFull': now.add(const Duration(minutes: 25)).millisecondsSinceEpoch,
        'dailyStreak': DateTime(2026, 12, 22, 8).millisecondsSinceEpoch,
      });
      await scheduleRetentionReminders(
        scheduler,
        unlockedLevel: 2,
        consent: true,
        now: now,
      );
      expect(calls.last.arguments, isEmpty);
      await scheduleRetentionReminders(
        scheduler,
        unlockedLevel: 3,
        consent: false,
        now: now,
      );
      expect(calls.last.arguments, isEmpty);
    },
  );

  test('wheel sectors reflect ledger probabilities', () {
    expect(spinWeights, [30, 25, 20, 12, 8, 5]);
    expect(spinPrizes, [50, 75, 100, 150, -1, 250]);
    expect(spinCenter(3), .81);
  });
  testWidgets('server claims set day, wheel angle and own ranking', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final server = _Server();
    final saves = SaveSession(null, null)
      ..identity = (uid: 'qa', provider: 'anonymous');
    final session = MonetizationSession(
      saves,
      ads: AdMobService(enabled: false, ios: false),
      wallet: server,
      catalog: null,
    );
    await tester.pumpWidget(
      MaterialApp(home: DailyVaultScreen(service: session, assist: false)),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Claim day 7');
    expect(find.text('Claimed today'), findsOneWidget);
    await tap('Spin');
    await tap('Free spin');
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Last prize · 150 coins'), findsOneWidget);
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      closeTo(3.19, .001),
    );
    await tap('Free spin claimed');
    expect(server.calls, 2);
    await tap('Leagues');
    expect(find.text('You'), findsOneWidget);
    expect(find.text('mSpeed Demon'), findsOneWidget);
    expect(find.text('Gold Vault'), findsOneWidget);
    await tap('Friends');
    expect(find.text('No verified scores yet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('offline challenge offers only practice in landscape', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: DailyVaultScreen(service: null, assist: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Challenge'));
    await tester.pumpAndSettle();
    expect(find.text('Play unranked practice'), findsOneWidget);
    expect(find.textContaining('competitive run'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('verified capacity and full heat fit narrow layouts', (
    tester,
  ) async {
    final progress = SessionProgress()
      ..keyCapacity = 7
      ..winStreakCount = 3;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 260,
            child: VaultStatus(
              progress,
              expiry: () => null,
              daily: () {},
              refill: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('5/7 Pass'), findsOneWidget);
    expect(find.textContaining('1 free Boss Shield'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
