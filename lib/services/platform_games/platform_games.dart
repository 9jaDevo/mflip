import 'dart:convert';

import 'package:flutter/services.dart';

import '../../data/cloud/cloud_sync_service.dart';
import '../../data/local/save_session.dart';
import '../../features/profile/achievements.dart';

enum PlatformGamingStatus { unavailable, signedOut, signedIn, linked, failed }

abstract interface class GamingPlatform {
  Future<bool?> authenticate({bool interactive = false});
  Future<String?> serverCode();
  Future<bool> showAchievements();
}

/// Game Center is a platform identity. Its signed proof is a separate future
/// binding from Sign in with Apple.
typedef GameCenterProof = ({
  String teamPlayerId,
  String bundleId,
  Uri publicKey,
  String signature,
  String salt,
  int timestamp,
});

abstract interface class GameCenterGateway {
  Future<GameCenterProof?> requestVerifiedPlayerProof();
}

class NativeGamingPlatform implements GamingPlatform {
  const NativeGamingPlatform();
  static const _channel = MethodChannel('mflip/games');
  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel
          .invokeMethod<T>(method, arguments)
          .timeout(const Duration(seconds: 30));
    } on Exception {
      return null;
    }
  }

  Future<String?> player() => _invoke<String>('player');
  Future<bool> unlock(String id, String player) async =>
      await _invoke<bool>('unlock', {'id': id, 'player': player}) ?? false;
  @override
  Future<bool?> authenticate({bool interactive = false}) =>
      _invoke<bool>(interactive ? 'signIn' : 'status');
  @override
  Future<String?> serverCode() => _invoke<String>('code');
  @override
  Future<bool> showAchievements() async =>
      await _invoke<bool>('achievements') ?? false;
}

class PlatformAccount {
  const PlatformAccount(this.save, this.platform);
  final SaveSession save;
  final GamingPlatform platform;
  Future<PlatformGamingStatus> status({bool interactive = false}) async {
    final signedIn = await platform.authenticate(interactive: interactive);
    return switch (signedIn) {
      null => PlatformGamingStatus.unavailable,
      false => PlatformGamingStatus.signedOut,
      true =>
        save.identity?.provider == 'playgames.google.com'
            ? PlatformGamingStatus.linked
            : PlatformGamingStatus.signedIn,
    };
  }

  Future<PlatformGamingStatus> link() async {
    final uid = save.identity?.uid;
    if (uid == null) return PlatformGamingStatus.failed;
    try {
      if (await platform.authenticate(interactive: true) != true) {
        return PlatformGamingStatus.signedOut;
      }
      final code = await platform.serverCode();
      if (code == null || code.isEmpty || save.identity?.uid != uid) {
        return PlatformGamingStatus.failed;
      }
      await save.link(AccountLinkRequest(AccountProvider.playGames, code));
      await save.sync(refresh: true);
      return PlatformGamingStatus.linked;
    } on StateError {
      return PlatformGamingStatus.failed;
    } on Exception {
      return PlatformGamingStatus.failed;
    }
  }

  Future<PlatformGamingStatus> recover() async {
    if (!save.canRecoverPlatformAccount) return PlatformGamingStatus.failed;
    try {
      if (await platform.authenticate(interactive: true) != true) {
        return PlatformGamingStatus.signedOut;
      }
      final code = await platform.serverCode();
      if (code == null || code.isEmpty) return PlatformGamingStatus.failed;
      await save.recoverPlatformAccount(code);
      return PlatformGamingStatus.linked;
    } on StateError {
      return PlatformGamingStatus.failed;
    } on Exception {
      return PlatformGamingStatus.failed;
    }
  }
}

/// Persist acknowledgments only after the provider responds. The synced
/// campaign achievement set is the durable offline queue.
class PlatformAchievementSync {
  const PlatformAchievementSync(this.save, this.platform);
  final SaveSession save;
  final NativeGamingPlatform platform;
  Future<int> flush() async {
    const config = String.fromEnvironment('MFLIP_PGS_ACHIEVEMENTS');
    if (config.isEmpty) return 0;
    final mapping = jsonDecode(config);
    final auth = save.cloud?.auth;
    final uid = save.identity?.uid;
    if (mapping is! Map || uid == null || auth is! PlatformRecoveryAuth) {
      return 0;
    }
    final player = await platform.player();
    final code = await platform.serverCode();
    if (player == null ||
        code == null ||
        !await (auth as PlatformRecoveryAuth).verifyPlayGamesOwner(uid, code) ||
        await platform.player() != player ||
        save.identity?.uid != uid) {
      return 0;
    }
    final key = 'pgs-ack:$uid:$player';
    final acknowledged =
        (save.transactions[key] as List?)?.whereType<String>().toSet() ??
        <String>{};
    var count = 0;
    for (final item in Achievement.values.where(
      (item) => item.unlocked(save.progress.achievements),
    )) {
      final external = mapping[item.id];
      if (external is! String ||
          external.isEmpty ||
          save.identity?.uid != uid) {
        continue;
      }
      if (acknowledged.contains(external)) continue;
      if (await platform.unlock(external, player)) {
        acknowledged.add(external);
        save.transactions[key] = acknowledged.toList();
        await save.persist();
        count++;
      }
    }
    return count;
  }
}
