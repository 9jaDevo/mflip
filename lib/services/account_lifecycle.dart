import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../data/cloud/cloud_sync_service.dart';
import '../data/local/atomic_save_repository.dart';
import '../data/local/save_session.dart';
import 'card_export.dart' show clearCard;
import 'device_platform.dart';
import 'monetization/wallet_client.dart';

final class AccountLifecycle {
  AccountLifecycle(this.saves, this.device);
  static String? failureCode(Object error) =>
      error is FirebaseAuthException ? error.code : null;
  final SaveSession saves;
  final DevicePlatform device;
  static const _appleEnabled = bool.fromEnvironment('MFLIP_APPLE_AUTH');
  bool get appleAvailable => device == DevicePlatform.ios && _appleEnabled;
  static final _rng = Random.secure();
  static String _secret() => List.generate(
    32,
    (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static Uri? get endpoint {
    const value = String.fromEnvironment('MFLIP_ACCOUNT_URL');
    final uri = FirebaseWalletClient.qaEndpoint(value);
    return uri?.scheme == 'https' || kDebugMode ? uri : null;
  }

  Future<(AuthorizationCredentialAppleID, String)> _appleCredential() async {
    if (!appleAvailable || !await SignInWithApple.isAvailable()) {
      throw StateError('Apple sign-in unavailable');
    }
    final nonce = _secret();
    final result = await SignInWithApple.getAppleIDCredential(
      scopes: const [],
      nonce: sha256.convert(utf8.encode(nonce)).toString(),
    );
    if (result.identityToken == null) {
      throw StateError('Apple token unavailable');
    }
    return (result, nonce);
  }

  Future<void> linkApple() async {
    final owner = saves.identity?.uid;
    if (owner == null || saves.deletionPending) {
      throw StateError('Connect account first');
    }
    final (result, nonce) = await _appleCredential();
    if (saves.identity?.uid != owner) throw StateError('Account changed');
    await saves.link(
      AccountLinkRequest(
        AccountProvider.apple,
        result.identityToken!,
        rawNonce: nonce,
      ),
    );
  }

  Future<String> _recentToken(
    User user,
    Future<String?> Function() gamesCode,
  ) async {
    if (user.providerData.any((p) => p.providerId == 'apple.com')) {
      final (result, nonce) = await _appleCredential();
      final check = await user.reauthenticateWithCredential(
        OAuthProvider(
          'apple.com',
        ).credential(idToken: result.identityToken, rawNonce: nonce),
      );
      if (check.user?.uid != user.uid) {
        throw StateError('Apple account differs');
      }
      await FirebaseAuth.instance.revokeTokenWithAuthorizationCode(
        result.authorizationCode,
      );
    } else if (!user.isAnonymous) {
      final code = await gamesCode();
      final auth = saves.cloud?.auth;
      if (code == null ||
          auth is! PlatformRecoveryAuth ||
          !await (auth as PlatformRecoveryAuth).verifyPlayGamesOwner(
            user.uid,
            code,
          )) {
        throw StateError('Sign in with the linked provider to continue');
      }
    }
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Account changed');
    }
    return (await user.getIdToken(true)) ??
        (throw StateError('Identity unavailable'));
  }

  Future<bool> _request(
    Uri uri,
    String path,
    String proof, [
    String? token,
  ]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client
          .postUrl(uri.replace(path: path))
          .timeout(const Duration(seconds: 8));
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      request.write(jsonEncode({'proof': proof}));
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 404 && path.endsWith('receipt')) return false;
      if (response.statusCode != 200 ||
          (jsonDecode(body) as Map)['deleted'] != true) {
        throw StateError('Deletion not confirmed');
      }
      return true;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> delete({required Future<String?> Function() gamesCode}) async {
    final repository = saves.repository;
    if (repository is! AtomicSaveRepository) {
      throw StateError('Local save unavailable');
    }
    await clearCard();
    final previous = await repository.deletionProof();
    final user = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;
    if (previous == null && saves.identity == null && user == null) {
      await saves.pauseForDeletion();
      if (saves.identity != null ||
          Firebase.apps.isNotEmpty &&
              FirebaseAuth.instance.currentUser != null) {
        saves.deletionPending = false;
        throw StateError('Account connected. Confirm again.');
      }
      await repository.eraseAccount();
      return;
    }
    final target = endpoint;
    if (target == null) throw StateError('Account service unavailable');
    final proof = previous ?? _secret();
    if (previous == null) {
      // Persist a receipt before the request. It carries no account identifier.
      if (user == null || user.uid != saves.identity?.uid) {
        throw StateError('Connect the original account');
      }
      final token = await _recentToken(user, gamesCode);
      await saves.pauseForDeletion();
      await repository.rememberDeletion(proof);
      await _request(target, '/account/delete', proof, token);
    } else if (!await _request(target, '/account/deletion-receipt', proof)) {
      if (user == null || user.uid != saves.identity?.uid) {
        throw StateError('Connect the original account');
      }
      final token = await _recentToken(user, gamesCode);
      await _request(target, '/account/delete', proof, token);
    }
    if (Firebase.apps.isNotEmpty) await FirebaseAuth.instance.signOut();
    // Monetization is available only in an opt-in QA build in this phase.
    try {
      if (await Purchases.isConfigured) await Purchases.logOut();
    } on Object {
      /* The retired session is disposed by the caller. */
    }
    await repository.eraseAccount();
  }
}
