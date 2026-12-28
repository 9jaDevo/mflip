import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/mflip_save_data.dart';
import 'contracts.dart';

typedef AccessToken = Future<String?> Function();

/// Shared web and native HTTPS adapter with an injected credential source.
final class HttpServices
    implements
        ProfileRepository,
        SponsorRepository,
        ContestRepository,
        BossReplayRepository {
  HttpServices(this.origin, this.accessToken, {http.Client? client})
    : _client = client ?? http.Client();
  final Uri origin;
  final AccessToken accessToken;
  final http.Client _client;

  void close() => _client.close();

  static Uri? configuredOrigin(String value, {required bool emulator}) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    if (uri.scheme == 'https' ||
        emulator &&
            uri.scheme == 'http' &&
            ['localhost', '127.0.0.1'].contains(uri.host)) {
      return uri;
    }
    return null;
  }

  Future<Json> _call(
    String path, {
    Json? body,
    Map<String, String>? query,
  }) async {
    final request = http.Request(
      body == null ? 'GET' : 'POST',
      origin.replace(path: path, queryParameters: query),
    );
    request.followRedirects = false;
    if (body != null) {
      final token = await accessToken().timeout(const Duration(seconds: 5));
      if (token == null) throw const AccountFailure('authentication-required');
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      await response.stream.drain<void>().timeout(const Duration(seconds: 3));
      throw AccountFailure('service-${response.statusCode}');
    }
    final bytes = await response.stream
        .fold<List<int>>([], (all, chunk) {
          if (all.length + chunk.length > 65536) {
            throw const FormatException('Response too large');
          }
          return all..addAll(chunk);
        })
        .timeout(const Duration(seconds: 8));
    return readObject(jsonDecode(utf8.decode(bytes)));
  }

  static DateTime _date(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true);
  PlayerProfileData _profile(Json data) => (
    serverNow: _date(data['serverNow']),
    titles: parseSeasonalAwards(data['titles']),
    humorousTitles: data['humorousTitles'] == true,
  );
  @override
  Future<PlayerProfileData> profile() async =>
      _profile(await _call('/profile', body: {}));
  @override
  Future<PlayerProfileData> setHumorousTitles(bool enabled) async => _profile(
    await _call('/titles/preference', body: {'humorousTitles': enabled}),
  );
  @override
  Future<SponsorSnapshot> placements() async {
    final data = await _call('/sponsors/placements');
    final clock = _date(data['serverNow']);
    final rows = data['placements'] as List<Object?>;
    if (rows.length > 9) throw const FormatException('Too many placements');
    final result = <SponsorPlacement>[];
    for (final value in rows) {
      final row = readObject(value);
      final slot = SponsorSlot.values.byName(row['slot'] as String);
      final url = Uri.tryParse(row['url'] as String? ?? '');
      final id = row['id'] as String;
      if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(id)) continue;
      final placement = SponsorPlacement(
        id: id,
        slot: slot,
        business: row['business'] as String,
        message: row['message'] as String,
        starts: _date(row['start']),
        ends: _date(row['end']),
        destination:
            slot != SponsorSlot.mystery &&
                url?.scheme == 'https' &&
                url!.host.isNotEmpty &&
                url.userInfo.isEmpty
            ? url
            : null,
      );
      if (placement.activeAt(clock)) result.add(placement);
    }
    return (
      serverNow: clock,
      placements: List<SponsorPlacement>.unmodifiable(result),
    );
  }

  @override
  Future<List<int>> creative(String id) async => base64Decode(
    (await _call('/sponsors/creative', query: {'id': id}))['png'] as String,
  );
  @override
  Future<void> record(
    String id, {
    required bool click,
    required bool consent,
  }) async {
    if (consent) {
      await _call(
        '/sponsors/metric',
        body: {
          'id': id,
          'kind': click ? 'click' : 'impression',
          'consent': true,
        },
      );
    }
  }

  Set<String> _bossIds = {};
  @override
  bool isBoss(String id) => _bossIds.contains(id);
  @override
  Future<String> startBoss(String id) async {
    final ticket = await _call('/contests/boss-start', body: {'id': id});
    if (ticket['rules'] != 2 || ticket['level'] != 10) {
      throw const AccountFailure('unsupported-rules');
    }
    return ticket['id'] as String;
  }

  @override
  Future<int> finishBoss(String id, String ticket, List<int> taps) async =>
      (await _call(
            '/contests/boss-finish',
            body: {'id': id, 'ticket': ticket, 'taps': taps},
          ))['score']
          as int;
  @override
  Future<List<ContestSummary>> contests() async {
    final data = await _call('/contests');
    _bossIds = (data['contests'] as List<Object?>)
        .take(9)
        .map(readObject)
        .where((d) => d['mode'] == 'boss' && d['rules'] == 2)
        .map((d) => d['id'] as String)
        .toSet();
    return (data['contests'] as List<Object?>)
        .take(9)
        .map(readObject)
        .map(
          (d) => (
            id: d['id'] as String,
            title: d['title'] as String,
            starts: _date(d['start']),
            ends: _date(d['end']),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> join(String id) async {
    await _call('/contests/join', body: {'id': id});
  }

  @override
  Future<void> submitVerifiedDaily(String id) async {
    await _call('/contests/submit', body: {'id': id});
  }

  @override
  Future<List<Standing>> contestStandings(String id) async {
    final data = await _call('/contests/scores', body: {'id': id});
    return (data['players'] as List<Object?>)
        .take(50)
        .map(readObject)
        .map(
          (r) => (
            player: r['player'] as String,
            score: r['score'] as int,
            elapsedMs: r['elapsedMs'] as int,
            titles: parseSeasonalAwards(r['titles']),
          ),
        )
        .toList(growable: false);
  }
}
