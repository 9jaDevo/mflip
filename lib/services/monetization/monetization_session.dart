import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/local/save_session.dart';
import '../../data/models/mflip_save_data.dart';
import '../../engine/retention/retention_rules.dart';
import '../device_platform.dart';
import '../telemetry.dart';
import 'admob_service.dart';
import 'contracts.dart';
import 'wallet_client.dart';

typedef ApplyContinue = bool Function(String attempt);

/// A persisted outbox holds operation IDs and ad challenges. SDK callbacks
/// can request a refresh. Only a server response can settle an action.
final class MonetizationSession {
  MonetizationSession(
    this.saves, {
    required this.ads,
    required this.wallet,
    required this.catalog,
    this.platform = DevicePlatform.other,
  });
  final SaveSession saves;
  final DevicePlatform platform;
  final AdMobService ads;
  final WalletGateway? wallet;
  final PurchaseCatalog? catalog;
  final authoritative = ValueNotifier<WalletView?>(null);
  String get _device =>
      saves.transactions.putIfAbsent('device', saves.newRunId) as String;
  ApplyContinue? applyContinue;
  ApplyContinue? applyKey;
  void Function(int coins)? onCampaignCoinsEarned;
  bool _busy = false;
  bool get supportsVerifiedAds =>
      wallet != null && ads.verifiedRewardUnit != null;
  String? get uid => saves.deletionPending ? null : saves.identity?.uid;

  String? _walletOwner;
  Future<void> refresh() async {
    final owner = uid;
    final gateway = wallet;
    if (_walletOwner != owner) {
      _walletOwner = owner;
      authoritative.value = null;
    }
    if (owner == null || gateway == null) return;
    try {
      final next = await gateway.wallet(owner);
      if (uid != owner) return;
      final current = authoritative.value;
      if (current == null || current.revision <= next.revision) {
        authoritative.value = next;
      }
    } on Exception {
      // Fail closed for forced ads and premium benefits until refreshed.
      if (uid == owner) authoritative.value = null;
    }
  }

  Future<String> action(WalletAction action) async {
    final owner = uid;
    final gateway = wallet;
    if (owner == null || gateway == null || _busy) {
      return 'QA wallet unavailable';
    }
    _busy = true;
    try {
      final previous = saves.transactions['walletAction'] as Json?;
      if (previous != null &&
          (previous['action'] != action.name || previous['uid'] != owner)) {
        return 'Recover the pending wallet action first';
      }
      final id = previous?['id'] as String? ?? saves.newRunId();
      saves.transactions['walletAction'] = {
        'id': id,
        'uid': owner,
        'action': action.name,
      };
      await saves.persist();
      if (saves.localError.value) return 'Local save unavailable';
      try {
        final next = await gateway.action(owner, action, id);
        if (uid != owner) return 'Wallet action pending';
        if ((authoritative.value?.revision ?? -1) <= next.revision) {
          authoritative.value = next;
        }
        final delta = next.coinDelta ?? 0;
        if (delta != 0) {
          MobileTelemetry.events.emit(
            delta > 0 ? TelemetryEvent.coin_source : TelemetryEvent.coin_sink,
            {
              'amount': delta.abs(),
              'source': action.name,
              'balance_after': next.paidCoins + next.promoCoins,
            },
            occurrence: id,
          );
        }
        final booster = switch (action) {
          WalletAction.takeFlash => Booster.flash,
          WalletAction.takeMagnet => Booster.magnet,
          WalletAction.takeShield => Booster.bossShield,
          WalletAction.takeWildcard => Booster.wildcard,
          WalletAction.takeExtraMoves => Booster.extraMoves,
          _ => null,
        };
        final keys = switch (action) {
          WalletAction.takeKey => 1,
          WalletAction.takeFullKeys => 7,
          _ => 0,
        };
        if (booster != null || keys != 0) {
          saves.progress.grantLocalItem(id, booster: booster, keys: keys);
        }
      } on WalletRequestException catch (error) {
        if (error.status == 409 || error.status == 400) {
          saves.transactions.remove('walletAction');
          await saves.persist();
          return error.message;
        }
        return 'Wallet action pending';
      }
      saves.transactions.remove('walletAction');
      await saves.persist();
      return 'Wallet updated';
    } on Exception {
      return 'Wallet action pending';
    } finally {
      _busy = false;
    }
  }

  Future<void> recoverAction() async {
    final pending = saves.transactions['walletAction'] as Json?;
    if (pending != null && pending['uid'] == uid) {
      await action(WalletAction.values.byName(pending['action'] as String));
    }
  }

  Future<String> rewarded(
    RewardPlacement placement, {
    String? attempt,
    String? booster,
    int? originalCoins,
  }) async {
    final unit = ads.verifiedRewardUnit, owner = uid;
    final gateway = wallet;
    if (owner == null || unit == null || gateway == null || _busy) {
      return 'Verified ad unavailable';
    }
    _busy = true;
    try {
      if (await _recoverReward(owner, gateway) == 'Verification pending') {
        return 'Previous ad verification pending';
      }
      if (placement == RewardPlacement.doubleClear &&
          ![50, 75, 100].contains(originalCoins)) {
        return 'This clear is ineligible';
      }
      final id = await gateway.challenge(
        owner,
        placement,
        unit,
        _device,
        attempt: attempt,
        booster: booster,
      );
      saves.transactions['reward'] = {
        'id': id,
        'uid': owner,
        'placement': placement.name,
        'attempt': attempt,
        'coins': originalCoins,
      };
      await saves.persist();
      if (saves.localError.value) return 'Local save unavailable';
      final outcome = await ads.rewarded(unit: unit, uid: owner, challenge: id);
      if (outcome == AdOutcome.unavailable || outcome == AdOutcome.failed) {
        saves.transactions.remove('reward');
        await saves.persist();
        return 'Ad unavailable. Please try again later.';
      }
      // A dismissal does not issue any grant. Check for a signed server
      // settlement separately, including after a restart.
      return await _recoverReward(owner, gateway);
    } on WalletRequestException catch (error) {
      return error.message;
    } on Exception {
      return 'Verification pending';
    } finally {
      _busy = false;
    }
  }

  void abandonContinue() {
    final pending = saves.transactions['reward'] as Json?;
    if (pending?['placement'] == RewardPlacement.continueRun.name) {
      saves.transactions.remove('reward');
      unawaited(saves.persist());
    }
  }

  Future<void> recoverReward() async {
    final owner = uid, gateway = wallet;
    if (owner == null || gateway == null || _busy) return;
    _busy = true;
    try {
      await _recoverReward(owner, gateway);
    } on Exception {
      // A later foreground transition or explicit refresh will retry.
    } finally {
      _busy = false;
    }
  }

  Future<String> _recoverReward(String owner, WalletGateway gateway) async {
    final pending = saves.transactions['reward'] as Json?;
    if (pending == null) return 'No pending reward';
    if (pending['uid'] != owner) return 'Verification pending';
    final status = await gateway.reward(
      owner,
      pending['id'] as String,
      _device,
    );
    if (uid != owner) return 'Verification pending';
    if (status == RewardState.pending) return 'Verification pending';
    if (status == RewardState.settled) {
      final attempt = pending['attempt'] as String?;
      if (pending['placement'] == RewardPlacement.continueRun.name) {
        if (attempt == null || !(applyContinue?.call(attempt) ?? false)) {
          return 'Verification pending';
        }
      } else if (pending['placement'] == RewardPlacement.vaultKey.name &&
          pending['attempt'] == 'campaign') {
        if (!(applyKey?.call(pending['id'] as String) ?? false)) {
          return 'Verification pending';
        }
      } else if (pending['placement'] == RewardPlacement.doubleClear.name &&
          attempt != null) {
        final coins = pending['coins'] as int;
        if (saves.progress.settleDoubleClear(attempt, coins)) {
          onCampaignCoinsEarned?.call(coins);
        }
      }
    }
    saves.transactions.remove('reward');
    await saves.persist();
    if (status == RewardState.settled && !saves.localError.value) {
      MobileTelemetry.events.emit(TelemetryEvent.ad_rewarded_completed, {
        'placement': pending['placement'] as String,
        'platform': platform.name,
      }, occurrence: pending['id'] as String);
    }
    await refresh();
    return status == RewardState.settled
        ? 'Reward verified'
        : 'Ad reward expired';
  }

  Future<void> naturalTransition(
    int level,
    LevelTransition transition,
    bool Function() stillValid,
  ) async {
    if (!ads.enabled || wallet == null || level <= 5) return;
    // A slow or offline wallet is a reason to skip the ad.
    try {
      await refresh().timeout(const Duration(milliseconds: 900));
    } on TimeoutException {
      return;
    }
    bool allowed() =>
        stillValid() &&
        interstitialEligible(
          level: level,
          transition: transition,
          now: DateTime.now(),
          lastShown: DateTime.tryParse(
            saves.transactions['lastInterstitial'] as String? ?? '',
          ),
          entitlements: authoritative.value?.entitlements,
        );
    await ads.interstitial(
      allowed: allowed,
      onShown: () {
        saves.transactions['lastInterstitial'] = DateTime.now()
            .toUtc()
            .toIso8601String();
        unawaited(saves.persist());
      },
    );
  }
}
