import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import '../../data/models/mflip_save_data.dart';
import '../../features/profile/seasonal_titles.dart';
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

typedef DailyTicket = ({String id, String date});
typedef DailyCrown = ({String date, int coins, int score, int stars});
typedef Standing = ({
  String player,
  int score,
  int elapsedMs,
  List<SeasonalAward> titles,
});

enum LeaderboardCategory { weekly, allTime, friends, cohort }

abstract interface class CompetitionGateway {
  Future<DailyTicket> startDaily(String uid);
  Future<DailyCrown> submitDaily(String uid, String id, List<int> taps);
  Future<List<Standing>> leaderboard(String uid, LeaderboardCategory category);
}

final class RetentionStatus {
  RetentionStatus(Json json)
    : date = DateTime.parse('${json['date']}T00:00:00Z'),
      serverNow = json['serverNow'] is int
          ? DateTime.fromMillisecondsSinceEpoch(
              json['serverNow'] as int,
              isUtc: true,
            )
          : null,
      titles = parseSeasonalAwards(json['titles']),
      claimed = json['claimed'] as bool,
      earnedCoins = json['earnedCoins'] as int? ?? 0,
      placement = json['placement'] as int?,
      promoted = json['promoted'] as bool? ?? false,
      day = json['streak'] as int,
      bestLoginStreak = json['bestLoginStreak'] as int? ?? 0,
      player = json['player'] as String,
      tier = json['tier'] as String?,
      crown = json['crown'] as int?,
      free = _prize(json['free']),
      extra = _prize(json['extra']);
  // Zero denotes a historical claim for which no prize was recorded.
  static int? _prize(Object? value) {
    if (value == null) return null;
    final reward = readObject(value);
    return reward['booster'] == 'flash' ? -1 : reward['coins'] as int? ?? 0;
  }

  final DateTime date;
  final DateTime? serverNow;
  final List<SeasonalAward> titles;
  final String player;
  final String? tier;
  final bool claimed, promoted;
  final int earnedCoins, bestLoginStreak;
  final int? placement;
  final int day;
  final int? free, extra, crown;
}

abstract interface class RetentionGateway {
  Future<RetentionStatus> status(String uid);
}

final class FirebaseWalletClient
    implements
        WalletGateway,
        ReceiptLookup,
        CompetitionGateway,
        RetentionGateway {
  @override
  Future<RetentionStatus> status(String uid) async =>
      RetentionStatus(await _request(uid, '/retention-status', {}));

  @override
  Future<DailyTicket> startDaily(String uid) async {
    final j = await _request(uid, '/daily-start', {});
    return (id: j['id'] as String, date: j['date'] as String);
  }

  @override
  Future<DailyCrown> submitDaily(String uid, String id, List<int> taps) async {
    final j = await _request(uid, '/daily-submit', {
      'id': id,
      'taps': taps,
      'assist': false,
    });
    return (
      date: j['crown'] as String,
      coins: j['coins'] as int,
      score: j['score'] as int,
      stars: j['stars'] as int,
    );
  }

  @override
  Future<List<Standing>> leaderboard(
    String uid,
    LeaderboardCategory category,
  ) async {
    final j = await _request(uid, '/leaderboard', {'category': category.name});
    return [
      for (final row in (j['players'] as List).map(readObject))
        (
          player: row['player'] as String,
          score: row['score'] as int,
          elapsedMs: row['elapsedMs'] as int,
          titles: parseSeasonalAwards(row['titles']),
        ),
    ];
  }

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

  Future<String> createChallenge(String uid, Json data) async {
    final result = await _request(uid, '/challenges', data);
    final id = result['id'] as String;
    if (!RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(id)) {
      throw const FormatException('Invalid challenge ID');
    }
    return 'https://play.mflipgame.com/c/$id';
  }

  Future<Json> invites(String uid) => _request(uid, '/invites', {});
  Future<void> submitInvite(String uid, String code) async {
    final result = await _request(uid, '/invite-code', {'code': code});
    if (result['recorded'] != true) throw const FormatException();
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
    return WalletView.fromJson(
      readObject(json['wallet']),
      coinDelta: json['coinDelta'] as int?,
    );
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
      if (placement == RewardPlacement.vaultKey && attempt == 'campaign')
        'campaignKeys': true,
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
