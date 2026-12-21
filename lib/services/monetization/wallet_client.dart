import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import '../../data/models/mflip_save_data.dart';
import 'contracts.dart';

abstract interface class WalletGateway {
  Future<WalletView> wallet(String uid);
  Future<WalletView> action(String uid, WalletAction action, String id);
  Future<String> challenge(
    String uid,
    RewardPlacement placement,
    String unit,
    String device, {
    String? attempt,
    String? booster,
  });
  Future<RewardState> reward(String uid, String id, String device);
}

final class WalletRequestException implements Exception {
  const WalletRequestException(this.status, this.message);
  final int status;
  final String message;
}

abstract interface class ReceiptLookup {
  Future<ReceiptState> purchaseStatus(
    String uid,
    ShopProduct product,
    String transaction,
  );
}

final class FirebaseWalletClient implements WalletGateway, ReceiptLookup {
  @override
  Future<ReceiptState> purchaseStatus(
    String uid,
    ShopProduct product,
    String transaction,
  ) async {
    final result = await _request(uid, '/purchase-status', {
      'product': product.id,
      'transaction': transaction,
    });
    return ReceiptState.values.byName(result['state'] as String);
  }

  FirebaseWalletClient(this.endpoint);
  final Uri endpoint;
  static Uri? qaEndpoint(String config) {
    final uri = Uri.tryParse(config);
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path.isNotEmpty && uri.path != '/') {
      return null;
    }
    if (uri.scheme == 'https' && uri.host.isNotEmpty) return uri;
    if (uri.scheme == 'http' &&
        ['127.0.0.1', 'localhost', '10.0.2.2'].contains(uri.host)) {
      return uri;
    }
    return null;
  }

  Future<Json> _request(String uid, String path, [Json? data]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) {
      throw const WalletRequestException(401, 'Wallet identity unavailable');
    }
    final token = await user.getIdToken().timeout(const Duration(seconds: 8));
    if (token == null) {
      throw const WalletRequestException(401, 'Wallet identity unavailable');
    }
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final url = endpoint.replace(path: path);
      final request =
          await (data == null ? http.getUrl(url) : http.postUrl(url)).timeout(
            const Duration(seconds: 8),
          );
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (data != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(data));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final result = readObject(
        jsonDecode(
          await utf8.decoder
              .bind(response)
              .join()
              .timeout(const Duration(seconds: 8)),
        ),
      );
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw const WalletRequestException(401, 'Wallet identity changed');
      }
      if (response.statusCode >= 400) {
        throw WalletRequestException(
          response.statusCode,
          result['error'] as String? ?? 'Wallet unavailable',
        );
      }
      return result;
    } finally {
      http.close(force: true);
    }
  }

  @override
  Future<WalletView> wallet(String uid) async =>
      WalletView.fromJson(await _request(uid, '/wallet'));

  @override
  Future<WalletView> action(String uid, WalletAction action, String id) async {
    final json = await _request(uid, '/actions', {
      'action': action.name,
      'id': id,
    });
    return WalletView.fromJson(readObject(json['wallet']));
  }

  @override
  Future<String> challenge(
    String uid,
    RewardPlacement placement,
    String unit,
    String device, {
    String? attempt,
    String? booster,
  }) async {
    final json = await _request(uid, '/ad-challenges', {
      'placement': placement.wire,
      'unit': unit,
      'device': device,
      'attempt': attempt,
      'booster': booster,
    });
    return json['id'] as String;
  }

  @override
  Future<RewardState> reward(String uid, String id, String device) async {
    final json = await _request(uid, '/ad-status', {
      'id': id,
      'device': device,
    });
    return RewardState.values.byName(json['state'] as String);
  }
}
