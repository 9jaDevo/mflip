import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'contracts.dart';

/// The SDK returns purchase status. Only the wallet endpoint provides grants.
final class RevenueCatCatalog implements PurchaseCatalog {
  RevenueCatCatalog(this.testKey);
  final String testKey;
  @override
  String? transactionId;
  String? _uid;
  bool _busy = false;

  Future<bool> _configure(String uid) async {
    if (!testKey.startsWith('test_')) return false;
    if (_uid == null) {
      await Purchases.configure(
        PurchasesConfiguration(testKey)..appUserID = uid,
      );
      _uid = uid;
    }
    if (_uid != uid) {
      await Purchases.logIn(uid);
      _uid = uid;
    }
    return await Purchases.appUserID == uid;
  }

  Future<Map<ShopProduct, Package>> _packages() async {
    final offering = (await Purchases.getOfferings()).current;
    return {
      for (final package in offering?.availablePackages ?? <Package>[])
        for (final sku in ShopProduct.values)
          if (package.storeProduct.identifier == sku.id) sku: package,
    };
  }

  @override
  Future<List<ShopOffering>> offerings(String uid) async {
    if (_busy) return [];
    _busy = true;
    try {
      if (!await _configure(uid)) return [];
      return [
        for (final entry in (await _packages()).entries)
          (
            product: entry.key,
            title: entry.value.storeProduct.title,
            price: entry.value.storeProduct.priceString,
          ),
      ];
    } on Exception {
      return [];
    } finally {
      _busy = false;
    }
  }

  @override
  Future<PurchaseState> purchase(String uid, ShopProduct product) => _run(
    uid,
    () async {
      transactionId = null;
      final package = (await _packages())[product];
      if (package == null) return PurchaseState.unavailable;
      final result = await Purchases.purchase(PurchaseParams.package(package));
      final transaction = result.storeTransaction;
      if (transaction.productIdentifier == product.id &&
          transaction.transactionIdentifier.isNotEmpty) {
        transactionId = transaction.transactionIdentifier;
      }
      return PurchaseState.pendingVerification;
    },
  );

  @override
  Future<PurchaseState> restore(String uid) => _run(uid, () async {
    await Purchases.restorePurchases();
    return PurchaseState.pendingVerification;
  });

  Future<PurchaseState> _run(
    String uid,
    Future<PurchaseState> Function() task,
  ) async {
    if (_busy) return PurchaseState.unavailable;
    _busy = true;
    try {
      return await _configure(uid) ? await task() : PurchaseState.unavailable;
    } on PlatformException catch (error) {
      return switch (PurchasesErrorHelper.getErrorCode(error)) {
        PurchasesErrorCode.productAlreadyPurchasedError =>
          PurchaseState.alreadyOwned,
        PurchasesErrorCode.purchaseCancelledError => PurchaseState.cancelled,
        PurchasesErrorCode.paymentPendingError =>
          PurchaseState.pendingVerification,
        _ => PurchaseState.failed,
      };
    } on Exception {
      return PurchaseState.failed;
    } finally {
      _busy = false;
    }
  }
}
