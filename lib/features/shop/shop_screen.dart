import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';
import '../../services/monetization/wallet_client.dart';
import '../../services/telemetry.dart';
import '../desktop_panel.dart';
import 'shop_art.dart';

const _titles = {
  ShopProduct.starter: 'Starter Vault Bundle',
  ShopProduct.vaultPass: 'Vault Pass',
  ShopProduct.smallCoins: '500',
  ShopProduct.mediumCoins: '3,000',
  ShopProduct.largeCoins: '7,000',
  ShopProduct.boosterKit: 'Master Booster Kit',
  ShopProduct.annual: 'mFlip Ad-Free',
};

class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    required this.coins,
    this.service,
    this.restoreOnOpen = false,
  });
  final int coins;
  final MonetizationSession? service;
  final bool restoreOnOpen;
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> with WidgetsBindingObserver {
  MonetizationSession? get service => widget.service;
  final prices = <ShopProduct, String>{};
  String? owner;
  WalletView? wallet;
  bool loading = true, busy = false;
  String? message;
  Timer? poll;
  int checks = 0;
  ShopProduct? awaitingApproval;
  String get key => 'shopPending:$owner';
  Map<String, Object?>? get pending =>
      service?.saves.transactions[key] as Map<String, Object?>?;
  bool get online => wallet != null && owner != null && owner == service?.uid;
  bool get active =>
      wallet?.entitlements.vaultPassUntil?.isAfter(DateTime.now().toUtc()) ??
      false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load(restore: widget.restoreOnOpen));
  }

  @override
  void dispose() {
    poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy && !loading) {
      // Android can resume immediately after the store reports cancellation.
      unawaited(load(resuming: true));
    }
  }

  Future<void> load({bool restore = false, bool resuming = false}) async {
    if (busy) return;
    checks = 0;
    poll?.cancel();
    setState(() {
      loading = true;
      if (!resuming || owner != service?.uid) message = null;
      owner = service?.uid;
      wallet = null;
      prices.clear();
    });
    final session = service;
    final account = owner;
    final catalog = session?.catalog;
    if (account != null && session != null) {
      try {
        await session.refresh();
        if (!mounted) return;
        if (session.uid == account) {
          wallet = session.authoritative.value;
          if (catalog != null) {
            final offers = await catalog
                .offerings(account)
                .timeout(const Duration(seconds: 15));
            if (!mounted) return;
            if (session.uid == account) {
              for (final offer in offers) {
                if (offer.price.trim().isNotEmpty) {
                  prices[offer.product] = offer.price;
                }
              }
            }
          }
        }
      } on Exception {
        message = 'Store unavailable. Try again.';
      }
    }
    if (!mounted) return;
    setState(() => loading = false);
    if (restore && online && catalog != null) {
      await checkout(null);
    } else if (pending != null && online) {
      await check();
    }
  }

  Future<void> check() async {
    final item = pending;
    if (item == null || busy || !mounted) return;
    final session = service!;
    final legacy = item['sku'] == 'removeAds';
    final sku = legacy
        ? null
        : ShopProduct.values.byName(item['sku'] as String);
    final productId =
        item['productId'] as String? ??
        (sku == ShopProduct.starter
            ? 'mflip_starter_pack'
            : sku?.id ?? 'mflip_remove_ads');
    final id = item['transaction'];
    setState(() {
      busy = true;
      message = 'Awaiting purchase verification';
    });
    try {
      final gateway = session.wallet;
      if (id is! String || gateway is! ReceiptLookup) return;
      final status = await (gateway as ReceiptLookup).purchaseStatus(
        owner!,
        productId,
        id,
      );
      if (!mounted || session.uid != owner || status == ReceiptState.pending) {
        return;
      }
      await session.refresh();
      if (!mounted || session.uid != owner) return;
      wallet = session.authoritative.value;
      if (wallet == null) return;
      session.saves.transactions.remove(key);
      message = status == ReceiptState.verified
          ? switch (sku) {
              null => 'Lifetime ad removal verified',
              ShopProduct.smallCoins ||
              ShopProduct.mediumCoins ||
              ShopProduct.largeCoins =>
                'Purchase verified · +${_titles[sku]} Vault Coins',
              _ => 'Purchase verified · ${_titles[sku]}',
            }
          : 'Purchase reversed';
      await session.saves.persist();
      if (status == ReceiptState.verified && !session.saves.localError.value) {
        MobileTelemetry.events.emit(TelemetryEvent.iap_purchase_success, {
          'product_id': productId,
          'platform': session.platform.name,
        }, occurrence: id);
      }
    } on Exception {
      message = 'Verification pending. Check your connection.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (pending != null && id != null && checks++ < 6) {
          poll = Timer(const Duration(seconds: 3), check);
        }
      }
    }
  }

  Future<void> checkout(ShopProduct? sku) async {
    final session = service;
    final catalog = session?.catalog;
    if (busy ||
        !online ||
        loading ||
        session == null ||
        catalog == null ||
        (sku != null && pending != null)) {
      return;
    }
    poll?.cancel();
    setState(() {
      busy = true;
      message = sku == null ? 'Restoring purchases…' : 'Opening checkout…';
    });
    try {
      final result = sku == null
          ? await catalog.restore(owner!)
          : await catalog.purchase(owner!, sku);
      if (session.uid != owner) return;
      message = switch (result) {
        PurchaseState.cancelled => 'Purchase cancelled',
        PurchaseState.failed => 'Store request failed. Please try again.',
        PurchaseState.unavailable => 'Product unavailable. Refresh the shop.',
        PurchaseState.alreadyOwned => 'Already owned. Use Restore Purchases.',
        PurchaseState.pendingVerification => 'Awaiting purchase verification',
      };
      if (result == PurchaseState.pendingVerification &&
          sku != null &&
          catalog.transactionId == null) {
        // A deferred payment has no receipt reference yet. Only a later
        // authenticated refresh can reveal its benefits.
        awaitingApproval = sku;
        message = 'Payment pending · Check the store before retrying';
      } else if (result == PurchaseState.pendingVerification && sku != null) {
        session.saves.transactions[key] = {
          'sku': sku.name,
          'productId': sku.id,
          'transaction': catalog.transactionId,
        };
        await session.saves.persist();
        checks = 0;
      } else if (result == PurchaseState.pendingVerification ||
          result == PurchaseState.alreadyOwned) {
        await session.refresh();
        wallet = session.authoritative.value;
        if (sku == null) {
          message = wallet == null
              ? 'Restore pending. Reconnect to refresh.'
              : 'Restore requested · Verified wallet refreshed';
        }
      }
    } on Exception {
      message = 'Store unavailable. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && pending != null) await check();
  }

  Future<void> claim() async {
    if (busy || !online) return;
    setState(() => busy = true);
    final result = await service!.action(WalletAction.passCheckIn);
    await service!.refresh();
    if (mounted) {
      setState(() {
        wallet = service!.authoritative.value;
        message = result == 'Wallet updated' ? 'Daily claim verified' : result;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width -
                MediaQuery.paddingOf(context).horizontal >=
            680 &&
        MediaQuery.textScalerOf(context).scale(14) <= 17;
    final status = loading
        ? 'Loading offerings…'
        : service?.catalog == null
        ? 'Store unavailable'
        : !online
        ? 'Offline · Reconnect to shop'
        : message ??
              (prices.isEmpty
                  ? 'No products available'
                  : 'Test Store · QA prices only');
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: const Color(0xff191117),
        body: SafeArea(
          child: Center(
            child: DesktopPanel(
              designWidth: 940,
              child: Column(
                children: [
                  Row(
                    children: [
                      const BackButton(color: gold),
                      const Expanded(
                        child: FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Vault Shop',
                            style: TextStyle(
                              fontFamily: 'serif',
                              color: gold,
                              fontSize: 27,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      if (wide) ...[restoreButton(), const SizedBox(width: 18)],
                      const Icon(Icons.monetization_on, color: gold, size: 21),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              MediaQuery.sizeOf(context).width.clamp(0, 520) *
                              .21,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${widget.coins}',
                            semanticsLabel:
                                '${widget.coins} local Vault Coins for Flash Peeks',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Refresh shop',
                        onPressed: busy || loading ? null : load,
                        icon: const Icon(Icons.refresh, color: jade),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              status,
                              style: const TextStyle(color: jade, fontSize: 13),
                            ),
                          ),
                          if (!wide) restoreButton(),
                        ],
                      ),
                    ),
                  ),
                  if (loading) const LinearProgressIndicator(color: jade),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(14, wide ? 10 : 2, 14, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Wrap(
                              spacing: 24,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'Spendable on Flash Peeks · ${widget.coins} local coins',
                                  style: const TextStyle(color: gold),
                                ),
                                if (online)
                                  Text(
                                    'For Relic Magnets · ${wallet!.paidCoins} paid + ${wallet!.promoCoins} reward coins',
                                    style: const TextStyle(color: gold),
                                  ),
                              ],
                            ),
                          ),
                          if (service?.catalog != null &&
                              status != 'Test Store · QA prices only')
                            const Text(
                              'Test Store · QA prices only',
                              style: TextStyle(color: gold),
                            ),
                          pair(ShopProduct.starter, ShopProduct.vaultPass),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Text('Vault Coin Packs', style: _heading),
                          ),
                          LayoutBuilder(
                            builder: (context, box) {
                              final compact =
                                  box.maxWidth < 310 ||
                                  MediaQuery.textScalerOf(context).scale(14) >
                                      18;
                              final coins = [
                                for (final sku in [
                                  ShopProduct.smallCoins,
                                  ShopProduct.mediumCoins,
                                  ShopProduct.largeCoins,
                                ])
                                  frame(
                                    sku,
                                    Column(
                                      children: [
                                        Treasure(
                                          sku,
                                          compact
                                              ? 104
                                              : box.maxWidth > 500
                                              ? 134
                                              : 84,
                                        ),
                                        Text(_titles[sku]!, style: _heading),
                                        const SizedBox(height: 8),
                                        buy(sku),
                                      ],
                                    ),
                                    padding: 6,
                                  ),
                              ];
                              if (compact) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: coins,
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 8,
                                children: [
                                  for (final card in coins)
                                    Expanded(child: card),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          pair(ShopProduct.boosterKit, ShopProduct.annual),
                          if (service != null)
                            TextButton(
                              onPressed: () async {
                                final opened = await service!.ads
                                    .privacySettings();
                                if (mounted && !opened) {
                                  setState(
                                    () => message =
                                        'No privacy options currently available',
                                  );
                                }
                              },
                              child: const Text('Privacy Settings'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _heading = TextStyle(
    fontFamily: 'serif',
    fontSize: 21,
    fontWeight: FontWeight.bold,
    color: gold,
  );
  Widget pair(ShopProduct a, ShopProduct b) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= 640
        ? IntrinsicHeight(
            child: Row(
              spacing: 14,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: feature(a, paired: true)),
                Expanded(child: feature(b, paired: true)),
              ],
            ),
          )
        : Column(
            spacing: 14,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [feature(a), feature(b)],
          ),
  );

  Widget frame(ShopProduct sku, Widget child, {double padding = 14}) {
    final pass = sku == ShopProduct.vaultPass;
    return Container(
      key: ValueKey(sku.id),
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: pass ? const Color(0xff4fa99e) : const Color(0xffb67b40),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pass
              ? const [Color(0xff145153), Color(0xff10222d)]
              : const [Color(0xff60361f), Color(0xff301b22), Color(0xff291823)],
        ),
      ),
      child: child,
    );
  }

  Widget restoreButton() => TextButton(
    onPressed: busy || loading || !online || service?.catalog == null
        ? null
        : () => checkout(null),
    child: const Text('Restore Purchases', style: TextStyle(color: gold)),
  );

  Widget feature(ShopProduct sku, {bool paired = false}) {
    final pass = sku == ShopProduct.vaultPass;
    final terms = wallet?.entitlements;
    final end = terms?.annualUntil?.toLocal();
    final renewal = terms?.annualCancelled == true ? 'Ends' : 'Renews';
    final benefits = switch (sku) {
      ShopProduct.starter =>
        '1,000 coins · 3 Flash Peeks · 2 Relic Magnets\n1 hour of unlimited keys',
      ShopProduct.vaultPass =>
        '7 maximum keys · Gold Vault skin · No forced ads\nClaim 100 coins daily, up to 3,000 per billing period.',
      ShopProduct.boosterKit =>
        '5 Flash Peeks · 3 Relic Magnets\n3 Boss Shields · 2 Wildcards',
      _ =>
        'One year without mandatory third-party ads. Optional reward ads and sponsor placements remain. Renews annually unless cancelled in your store.',
    };
    final claimed = wallet?.claimedToday ?? false;
    final capped = (wallet?.periodCoins ?? 0) >= 3000;
    final badge = pass
        ? (active
              ? 'ACTIVE'
              : wallet?.passExpired == true
              ? 'EXPIRED'
              : 'MONTHLY MEMBERSHIP')
        : sku == ShopProduct.annual
        ? terms?.permanentAdSuppression == true
              ? 'PERMANENT ACCESS'
              : terms?.annualActive == true && end != null
              ? 'ACTIVE · $renewal ${MaterialLocalizations.of(context).formatMediumDate(end)}'
              : end != null
              ? 'EXPIRED'
              : 'ANNUAL SUBSCRIPTION'
        : sku == ShopProduct.starter
        ? 'ONE-TIME BUNDLE'
        : '';
    return frame(
      sku,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badge.isNotEmpty)
                      Text(
                        badge,
                        style: const TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                          color: jade,
                        ),
                      ),
                    Text(_titles[sku]!, style: _heading),
                  ],
                ),
              ),
              Treasure(sku, sku == ShopProduct.starter ? 120 : 86),
            ],
          ),
          Text(
            benefits,
            style: const TextStyle(height: 1.45, color: Color(0xffffebd2)),
          ),
          if (pass)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${prices[sku] == null ? '' : '${prices[sku]} per month. '}Renews monthly until cancelled in store settings.',
                style: const TextStyle(fontSize: 12, color: Color(0xffb9dcd5)),
              ),
            ),
          if (paired) const Spacer(),
          const SizedBox(height: 12),
          if (pass && active)
            FilledButton(
              onPressed: busy || claimed || capped || !online ? null : claim,
              style: _button(true),
              child: Text(
                claimed
                    ? 'Claimed today'
                    : capped
                    ? 'Period limit reached'
                    : 'Claim 100 coins',
              ),
            )
          else
            buy(sku),
        ],
      ),
    );
  }

  ButtonStyle _button(bool pass) => FilledButton.styleFrom(
    backgroundColor: pass ? jade : gold,
    foregroundColor: ink,
    disabledBackgroundColor: Colors.black26,
    disabledForegroundColor: Colors.white70,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    textStyle: Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
  );
  Widget buy(ShopProduct sku) {
    final owned = wallet?.owned.contains(sku.id) == true;
    final suppressed =
        sku == ShopProduct.annual &&
        wallet?.entitlements.suppressForcedAds == true;
    final price = prices[sku];
    final waiting = awaitingApproval == sku || pending?['sku'] == sku.name;
    final label = owned
        ? 'Owned'
        : suppressed
        ? 'Forced ads removed'
        : waiting
        ? 'Pending'
        : loading
        ? 'Loading…'
        : price == null
        ? 'Unavailable'
        : sku == ShopProduct.vaultPass
        ? 'Subscribe · $price / month'
        : sku == ShopProduct.annual
        ? 'Subscribe · $price / year'
        : price;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: ValueKey('buy-${sku.name}'),
        style: _button(sku == ShopProduct.vaultPass),
        onPressed:
            owned ||
                suppressed ||
                waiting ||
                busy ||
                loading ||
                !online ||
                price == null ||
                pending != null
            ? null
            : () => checkout(sku),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
