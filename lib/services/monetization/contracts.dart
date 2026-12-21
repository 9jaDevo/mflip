enum RewardPlacement {
  continueRun('continue'),
  freeBooster('booster'),
  doubleClear('doubleClear'),
  vaultKey('key'),
  dailySpin('spin');

  const RewardPlacement(this.wire);
  final String wire;
}

enum ShopProduct {
  starter('mflip_starter_pack'),
  removeAds('mflip_remove_ads'),
  smallCoins('mflip_coins_small'),
  mediumCoins('mflip_coins_med'),
  largeCoins('mflip_coins_large'),
  boosterKit('mflip_booster_kit'),
  vaultPass('mflip_vault_pass_monthly');

  const ShopProduct(this.id);
  final String id;
}

typedef ShopOffering = ({ShopProduct product, String title, String price});

enum PurchaseState { pendingVerification, cancelled, failed, unavailable }

enum WalletAction { buyMagnet, freeSpin, passCheckIn }

enum AdOutcome { unavailable, failed, dismissed, earnedCallback }

enum RewardState { pending, settled, expired }

enum LevelTransition { next, map }

final class WalletView {
  WalletView.fromJson(Map<String, Object?> json)
    : paidCoins = json['paidCoins'] as int,
      promoCoins = json['promoCoins'] as int,
      keys = json['keys'] as int,
      maxKeys = json['maxKeys'] as int,
      revision = json['revision'] as int,
      boosters = Map.unmodifiable(
        (json['boosters'] as Map<String, Object?>).cast<String, int>(),
      ),
      entitlements = WalletEntitlements(
        suppressForcedAds: json['suppressForcedAds'] as bool,
        vaultPassUntil: _date(json['vaultPassUntil']),
        unlimitedKeysUntil: _date(json['unlimitedKeysUntil']),
        goldVault: json['goldVault'] as bool,
      );
  static DateTime? _date(Object? millis) => millis is int && millis > 0
      ? DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
      : null;
  final int paidCoins, promoCoins, keys, maxKeys, revision;
  final Map<String, int> boosters;
  final WalletEntitlements entitlements;
}

final class WalletEntitlements {
  const WalletEntitlements({
    required this.suppressForcedAds,
    required this.goldVault,
    this.vaultPassUntil,
    this.unlimitedKeysUntil,
  });
  final bool suppressForcedAds, goldVault;
  final DateTime? vaultPassUntil, unlimitedKeysUntil;
}

abstract interface class PurchaseCatalog {
  Future<List<ShopOffering>> offerings(String uid);
  Future<PurchaseState> purchase(String uid, ShopProduct product);
  Future<PurchaseState> restore(String uid);
}

bool interstitialEligible({
  required int level,
  required LevelTransition? transition,
  required DateTime now,
  required DateTime? lastShown,
  required WalletEntitlements? entitlements,
}) =>
    level > 5 &&
    transition != null &&
    entitlements != null &&
    !entitlements.suppressForcedAds &&
    (lastShown == null ||
        now.difference(lastShown) >= const Duration(seconds: 180));
