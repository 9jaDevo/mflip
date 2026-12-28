import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/features/shop/shop_screen.dart';
import 'package:mflip/services/monetization/admob_service.dart';
import 'package:mflip/services/monetization/contracts.dart';
import 'package:mflip/services/monetization/monetization_session.dart';
import 'package:mflip/services/monetization/wallet_client.dart';

class Store implements WalletGateway, ReceiptLookup, PurchaseCatalog {
  bool offline = false,
      claimed = false,
      active = false,
      expired = false,
      empty = false;
  bool annual = false, cancelled = false, lifetime = false;
  String? checkedProduct;
  int orders = 0, restores = 0, claims = 0;
  PurchaseState outcome = PurchaseState.pendingVerification;
  ReceiptState status = ReceiptState.pending;
  Completer<void>? wait;
  @override
  String get transactionId => 'receipt';
  @override
  Future<List<ShopOffering>> offerings(String uid) async {
    await wait?.future;
    return [
      if (!empty)
        for (final sku in ShopProduct.values)
          (product: sku, title: sku.id, price: '₦${sku.index + 1},000'),
    ];
  }

  @override
  Future<PurchaseState> purchase(String uid, ShopProduct product) async {
    orders++;
    return outcome;
  }

  @override
  Future<PurchaseState> restore(String uid) async {
    restores++;
    return outcome;
  }

  @override
  Future<ReceiptState> purchaseStatus(
    String uid,
    String productId,
    String transaction,
  ) async {
    expect(transaction, 'receipt');
    checkedProduct = productId;
    return status;
  }

  @override
  Future<WalletView> wallet(String uid) async {
    if (offline) throw const SocketException('offline');
    return WalletView.fromJson({
      'revision': orders + claims + restores,
      'paidCoins': status == ReceiptState.verified ? 500 : 0,
      'promoCoins': claimed ? 100 : 0,
      'keys': 5,
      'maxKeys': active ? 7 : 5,
      'claimedToday': claimed,
      'passExpired': expired,
      'owned': [if (restores > 0) ShopProduct.starter.id],
      'boosters': <String, Object?>{},
      'suppressForcedAds': active || annual || lifetime,
      'annualActive': annual,
      'annualCancelled': cancelled,
      'annualUntil': annual ? DateTime.utc(2099).millisecondsSinceEpoch : null,
      'permanentAdSuppression': lifetime,
      'vaultPassUntil': active
          ? DateTime.utc(2099).millisecondsSinceEpoch
          : null,
      'goldVault': active,
    });
  }

  @override
  Future<WalletView> action(String uid, WalletAction action, String id) async {
    expect(action, WalletAction.passCheckIn);
    claims++;
    claimed = true;
    return wallet(uid);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Store store;
  setUp(() => store = Store());
  Future<void> show(
    WidgetTester tester, {
    bool loading = false,
    int coins = 500,
    bool withCatalog = true,
    bool legacyPending = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final saves = SaveSession(null, null)
      ..identity = (uid: 'qa', provider: 'anonymous');
    if (legacyPending) {
      saves.transactions['shopPending:qa'] = {
        'sku': 'starter',
        'transaction': 'receipt',
      };
    }
    final session = MonetizationSession(
      saves,
      ads: AdMobService(enabled: false, ios: false),
      wallet: store,
      catalog: withCatalog ? store : null,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ShopScreen(coins: coins, service: session),
      ),
    );
    if (loading) {
      await tester.pump();
      return;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('verified wallet and ownership remain visible without offers', (
    tester,
  ) async {
    store
      ..status = ReceiptState.verified
      ..restores = 1
      ..active = true
      ..claimed = true;
    await show(tester, withCatalog: false);

    expect(find.text('Store unavailable'), findsOneWidget);
    expect(find.textContaining('500 paid + 100 reward coins'), findsOneWidget);
    expect(find.text('Owned'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('Claimed today'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Restore Purchases'),
          )
          .onPressed,
      isNull,
    );
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  void checkHeader(WidgetTester tester, int coins) {
    final title = tester.getRect(find.text('Vault Shop'));
    final icon = tester.getRect(find.byIcon(Icons.monetization_on));
    final amount = tester.getRect(find.text('$coins').first);
    final refresh = tester.getRect(find.byTooltip('Refresh shop'));
    expect(icon.left - title.right, greaterThanOrEqualTo(13.9));
    expect(amount.left - icon.right, greaterThanOrEqualTo(5.9));
    expect(refresh.left - amount.right, greaterThanOrEqualTo(7.9));
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'annual offer uses localized price and never offers legacy purchase',
    (tester) async {
      await show(tester);
      expect(find.text('mFlip Ad-Free'), findsOneWidget);
      expect(find.text('Subscribe · ₦2,000 / year'), findsOneWidget);
      expect(find.byKey(const ValueKey('mflip_remove_ads')), findsNothing);
    },
  );
  testWidgets('verified cancellation retains access through period end', (
    tester,
  ) async {
    store
      ..annual = true
      ..cancelled = true;
    await show(tester);
    expect(find.textContaining('ACTIVE · Ends'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('buy-annual')))
          .onPressed,
      isNull,
    );
  });
  testWidgets('lifetime owner cannot repurchase annual access', (tester) async {
    store.lifetime = true;
    await show(tester);
    expect(find.text('PERMANENT ACCESS'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('buy-annual')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('long local balance has separate space at every breakpoint', (
    tester,
  ) async {
    const balance = 123456789;
    await show(tester, coins: balance);
    for (final width in [320, 360, 679, 680, 800, 1100]) {
      tester.view.physicalSize = Size(
        width.toDouble(),
        width < 600 ? 740 : 360,
      );
      await tester.pumpAndSettle();
      checkHeader(tester, balance);
    }
  });
  testWidgets('revised starter shows retained items and verifies the new SKU', (
    tester,
  ) async {
    await show(tester);
    expect(find.byKey(const ValueKey('mflip_starter_pack')), findsNothing);
    expect(
      find.text(
        '1,000 coins · 3 Flash Peeks · 2 Relic Magnets\n1 hour of unlimited keys',
      ),
      findsOneWidget,
    );
    await tap(tester, find.byKey(const ValueKey('buy-starter')));
    expect(store.checkedProduct, 'mflip_starter_pack_v2');
    expect(find.text('Subscribe · ₦2,000 / year'), findsOneWidget);
  });

  testWidgets('legacy starter pending receipt still uses the original SKU', (
    tester,
  ) async {
    store
      ..status = ReceiptState.verified
      ..lifetime = true;
    await show(tester, legacyPending: true);
    expect(store.checkedProduct, 'mflip_starter_pack');
    expect(
      find.text('Purchase verified · Starter Vault Bundle'),
      findsOneWidget,
    );
    expect(find.text('PERMANENT ACCESS'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('buy-annual')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('all localized offers fit portrait and landscape', (
    tester,
  ) async {
    await show(tester);
    for (final product in ShopProduct.values) {
      expect(find.byKey(ValueKey(product.id)), findsOneWidget);
      expect(find.textContaining('₦${product.index + 1},000'), findsWidgets);
    }
    tester.view.physicalSize = const Size(800, 360);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Restore Purchases'));
    expect(store.restores, 1);
    expect(find.text('Owned'), findsOneWidget);
  });
  testWidgets('loading, unavailable, offline and retry', (tester) async {
    store.wait = Completer<void>();
    store.empty = true;
    await show(tester, loading: true);
    expect(find.text('Loading offerings…'), findsOneWidget);
    store.wait!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsNWidgets(7));
    store.offline = true;
    await tap(tester, find.byTooltip('Refresh shop'));
    expect(find.textContaining('Offline'), findsOneWidget);
    store.offline = false;
    store.empty = false;
    await tap(tester, find.byTooltip('Refresh shop'));
    expect(find.text('₦1,000'), findsOneWidget);
  });
  testWidgets('cancel, failure, pending lock and verified receipt', (
    tester,
  ) async {
    await show(tester);
    final button = find.byKey(const ValueKey('buy-smallCoins'));
    store.outcome = PurchaseState.cancelled;
    await tap(tester, button);
    expect(find.text('Purchase cancelled'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Purchase cancelled'), findsOneWidget);
    store.outcome = PurchaseState.failed;
    await tap(tester, button);
    expect(find.textContaining('failed'), findsOneWidget);
    store.outcome = PurchaseState.pendingVerification;
    await tap(tester, button);
    expect(find.text('Pending'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(store.orders, 3);
    expect(
      find.text('For Relic Magnets · 0 paid + 0 reward coins'),
      findsOneWidget,
    );
    checkHeader(tester, 500);
    store.status = ReceiptState.verified;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Purchase verified · +500 Vault Coins'), findsOneWidget);
    expect(
      find.text('Spendable on Flash Peeks · 500 local coins'),
      findsOneWidget,
    );
    expect(
      find.text('For Relic Magnets · 500 paid + 0 reward coins'),
      findsOneWidget,
    );
    checkHeader(tester, 500);
  });
  testWidgets('pass check-in and expiration', (tester) async {
    store.active = true;
    await show(tester);
    await tap(tester, find.text('Claim 100 coins'));
    expect(store.claims, 1);
    expect(find.text('Claimed today'), findsOneWidget);
    store.active = false;
    store.expired = true;
    await tap(tester, find.byTooltip('Refresh shop'));
    expect(find.text('EXPIRED'), findsOneWidget);
  });
}
