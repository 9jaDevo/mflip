import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/atomic_save_repository.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/services/monetization/admob_service.dart';
import 'package:mflip/services/monetization/contracts.dart';
import 'package:mflip/services/monetization/monetization_session.dart';
import 'package:mflip/services/monetization/wallet_client.dart';

void main() {
  test(
    'interstitial requires eligible level, navigation, verified non-payer and cooldown',
    () {
      final now = DateTime.utc(2026);
      const free = WalletEntitlements(
        suppressForcedAds: false,
        goldVault: false,
      );
      const payer = WalletEntitlements(
        suppressForcedAds: true,
        goldVault: false,
      );
      bool can({
        int level = 6,
        LevelTransition? route = LevelTransition.next,
        WalletEntitlements? status = free,
        int gap = 180,
      }) => interstitialEligible(
        level: level,
        transition: route,
        now: now,
        lastShown: now.subtract(Duration(seconds: gap)),
        entitlements: status,
      );
      expect(can(level: 5), isFalse);
      expect(can(route: null), isFalse);
      expect(can(status: null), isFalse);
      expect(can(status: payer), isFalse);
      expect(can(gap: 179), isFalse);
      expect(can(route: LevelTransition.map), isTrue);
    },
  );

  test(
    'pending wallet operation survives offline shutdown and reuses the original request ID',
    () async {
      final dir = await Directory.systemTemp.createTemp('mflip_wallet_test');
      addTearDown(() async => dir.delete(recursive: true));
      final repo = AtomicSaveRepository(dir);
      final local = SaveSession(repo, null)
        ..identity = (uid: 'player', provider: 'anonymous');
      final gateway = _Gateway();
      MonetizationSession session(SaveSession saves) => MonetizationSession(
        saves,
        ads: AdMobService(enabled: false, ios: false),
        wallet: gateway,
        catalog: null,
      );
      await session(local).action(WalletAction.freeSpin);
      final pending = (local.transactions['walletAction'] as Json)['id'];
      final restored = SaveSession(repo, await repo.load());
      expect(restored.transactions['walletAction'], isNotNull);
      gateway.online = true;
      final reopened = session(restored);
      await reopened.recoverAction();
      expect(gateway.seenIds, [pending, pending]);
      expect(restored.transactions['walletAction'], isNull);
      expect(reopened.authoritative.value?.promoCoins, 50);
      expect(restored.progress.coins, 500);
      expect(
        await reopened.ads.rewarded(unit: reopened.ads.sampleRewardUnit),
        AdOutcome.unavailable,
      );
    },
  );

  test(
    'reward remains pending without settlement and verified replay applies once',
    () async {
      final local = SaveSession(null, null)
        ..identity = (uid: 'player', provider: 'anonymous');
      final gateway = _Gateway()..online = true;
      final service = MonetizationSession(
        local,
        ads: AdMobService(enabled: false, ios: false),
        wallet: gateway,
        catalog: null,
      );
      local.transactions['reward'] = {
        'uid': 'player',
        'id': 'ad-reward',
        'placement': 'doubleClear',
        'attempt': 'first-clear',
        'coins': 75,
      };
      await service.recoverReward();
      expect(local.progress.coins, 500);
      expect(local.transactions['reward'], isNotNull);
      gateway.rewardState = RewardState.settled;
      final pending = local.transactions['reward'];
      await service.recoverReward();
      expect(local.progress.coins, 575);
      expect(local.transactions['reward'], isNull);
      local.transactions['reward'] = pending;
      await service.recoverReward();
      expect(local.progress.coins, 575);
      expect(local.transactions['reward'], isNull);
    },
  );
}

class _Gateway implements WalletGateway {
  bool online = false;
  RewardState rewardState = RewardState.pending;
  final seenIds = <String>[];
  @override
  Future<WalletView> wallet(String uid) async => WalletView.fromJson({
    'revision': 1,
    'paidCoins': 0,
    'promoCoins': 50,
    'keys': 5,
    'maxKeys': 5,
    'boosters': <String, Object?>{},
    'suppressForcedAds': false,
    'vaultPassUntil': null,
    'unlimitedKeysUntil': 0,
    'goldVault': false,
  });
  @override
  Future<WalletView> action(String uid, WalletAction action, String id) async {
    seenIds.add(id);
    if (!online) throw const SocketException('offline');
    return wallet(uid);
  }

  @override
  Future<String> challenge(
    String uid,
    RewardPlacement placement,
    String unit,
    String device, {
    String? attempt,
    String? booster,
  }) async => 'ad-reward';
  @override
  Future<RewardState> reward(String uid, String id, String device) async =>
      rewardState;
}
