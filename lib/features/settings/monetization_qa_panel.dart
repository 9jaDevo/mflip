import 'package:flutter/material.dart';

import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';

class MonetizationQaPanel extends StatefulWidget {
  const MonetizationQaPanel({super.key, required this.service});
  final MonetizationSession service;
  @override
  State<MonetizationQaPanel> createState() => _MonetizationQaPanelState();
}

class _MonetizationQaPanelState extends State<MonetizationQaPanel> {
  bool _busy = false;
  String? _message;
  List<ShopOffering> _offers = const [];
  MonetizationSession get _service => widget.service;

  Future<void> _run(Future<String> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await operation();
      if (mounted) setState(() => _message = result);
    } on Exception {
      if (mounted) setState(() => _message = 'Temporarily unavailable');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _purchase({ShopProduct? product}) async {
    final catalog = _service.catalog, uid = _service.uid;
    if (catalog == null || uid == null) {
      return 'QA purchase account unavailable';
    }
    final result = product == null
        ? await catalog.restore(uid)
        : await catalog.purchase(uid, product);
    await _service.refresh();
    return switch (result) {
      PurchaseState.pendingVerification =>
        'Sent to the store. Refresh the wallet after server verification.',
      PurchaseState.alreadyOwned => 'Already owned. Restore purchases.',
      PurchaseState.cancelled => 'Purchase cancelled',
      PurchaseState.failed => 'Store verification unavailable',
      PurchaseState.unavailable => 'Product unavailable',
    };
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Monetization QA'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: ValueListenableBuilder(
          valueListenable: _service.authoritative,
          builder: (context, wallet, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Local Vault Coins: ${_service.saves.progress.coins}'),
              if (wallet == null)
                const Text('Verified wallet unavailable')
              else ...[
                Text(
                  'Verified paid coins: ${wallet.paidCoins}   Reward coins: ${wallet.promoCoins}',
                ),
                Text('Verified keys: ${wallet.keys}/${wallet.maxKeys}'),
                if (wallet.entitlements.goldVault)
                  const Text('Vault Pass and Gold Vault entitlement active'),
              ],
              if (_message != null) Text(_message!),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await _service.recoverAction();
                        await _service.recoverReward();
                        await _service.refresh();
                        return 'Wallet status refreshed';
                      }),
                child: const Text('Refresh verification'),
              ),
              if (_service.ads.enabled) ...[
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await _service.ads.retryConsentForQa(
                            completedLevelOne:
                                _service.saves.progress.stars(1) > 0,
                          );
                          return _service.ads.consentDiagnostics;
                        }),
                  child: const Text('Retry consent check'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          final outcome = await _service.ads.rewarded(
                            unit: _service.ads.sampleRewardUnit,
                          );
                          return 'Google sample ad: ${outcome.name}';
                        }),
                  child: const Text('Play Google sample ad'),
                ),
              ],
              if (_service.wallet != null) ...[
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            _run(() => _service.action(WalletAction.freeSpin)),
                  child: const Text('Free daily spin'),
                ),
                if (wallet?.entitlements.goldVault ?? false)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _service.action(WalletAction.passCheckIn),
                          ),
                    child: const Text('Claim Vault Pass daily coins'),
                  ),
                if (wallet != null &&
                    wallet.promoCoins + wallet.paidCoins >= 220)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _service.action(WalletAction.buyMagnet),
                          ),
                    child: const Text('Redeem 220 verified coins for a magnet'),
                  ),
              ],
              if (_service.supportsVerifiedAds) ...[
                for (final booster in ['flash', 'magnet'])
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _service.rewarded(
                              RewardPlacement.freeBooster,
                              booster: booster,
                            ),
                          ),
                    child: Text(
                      'Watch ad for ${booster == 'flash' ? 'Flash Peek' : 'Relic Magnet'}',
                    ),
                  ),
                if (wallet?.keys == 0)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _service.rewarded(RewardPlacement.vaultKey),
                          ),
                    child: const Text('Watch ad for one Vault Key'),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => _service.rewarded(RewardPlacement.dailySpin),
                        ),
                  child: const Text('Watch ad for one extra spin'),
                ),
              ],
              if (_service.catalog case final PurchaseCatalog catalog) ...[
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          final uid = _service.uid;
                          if (uid == null) {
                            return 'QA purchase account unavailable';
                          }
                          _offers = await catalog.offerings(uid);
                          return _offers.isEmpty
                              ? 'No Test Store products available'
                              : 'Test Store products loaded';
                        }),
                  child: const Text('Load Test Store products'),
                ),
                for (final offer in _offers)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() => _purchase(product: offer.product)),
                    child: Text('${offer.title} · ${offer.price}'),
                  ),
                TextButton(
                  onPressed: _busy ? null : () => _run(_purchase),
                  child: const Text('Restore Purchases'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
