import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../engine/models/level_config.dart';
import '../../engine/progression/session_progress.dart';
import '../models/mflip_save_data.dart';
import 'cloud_sync_service.dart';

final class HttpCampaignRepository implements CampaignCloudRepository {
  String? _owner;
  int _revision = 0;
  final _acknowledged = <int, String>{};
  HttpCampaignRepository(
    this.endpoint,
    this.tokenFor,
    this.currentUid, {
    this.timeout = const Duration(seconds: 12),
    this.batchChapters = 32,
    this.batchBytes = 60 * 1024,
  });

  final Uri? endpoint;
  final Future<String?> Function(String uid) tokenFor;
  final String? Function() currentUid;
  final Duration timeout;
  final int batchChapters, batchBytes;

  static Uri? parseEndpoint(String value, {required bool localQa}) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    if (uri.scheme != 'https' &&
        !(localQa &&
            uri.scheme == 'http' &&
            (uri.host == '127.0.0.1' || uri.host == 'localhost'))) {
      return null;
    }
    return uri.replace(path: '/campaign-sync');
  }

  @override
  Future<CampaignData> merge(String uid, CampaignData local) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      return await _exchange(http, uid, local);
    } finally {
      http.close(force: true);
    }
  }

  Future<CampaignData> _exchange(
    HttpClient http,
    String uid,
    CampaignData local,
  ) async {
    if (_owner != uid) {
      _revision = 0;
      _acknowledged.clear();
      _owner = uid;
    }
    RangeError.checkValueInInterval(batchChapters, 1, 32);
    RangeError.checkValueInInterval(batchBytes, 16384, 61440);
    final chapters = {
      1,
      for (final id in local.ids) (id - 1) ~/ 10 + 1,
    }.toList()..sort();
    // Ascending pages let the server derive unlocks from consecutive clears.
    // A partial exchange is safe to replay after an interruption.
    final batch = <Json>[];
    final pending = <int, String>{};
    var size = 32;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      final body = <String, Object?>{
        'schemaVersion': 2,
        if (batch.length == 1) ...batch.single else 'batch': batch,
      };
      if (utf8.encode(jsonEncode(body)).length > batchBytes) {
        throw const FormatException('Campaign chapter too large');
      }
      await _post(http, uid, body);
      _acknowledged.addAll(pending);
      batch.clear();
      pending.clear();
      size = 32;
      await Future<void>.delayed(Duration.zero);
    }

    var scanned = 0;
    for (final n in chapters) {
      // Yield while checking already acknowledged chapters on warm sync.
      if (++scanned % 16 == 0) await Future<void>.delayed(Duration.zero);
      final page = local.chapter(n).toJson();
      // Legacy ownership is derived from merged evidence on each device.
      page['unlockedAchievements'] = n == 1
          ? (local.achievements
                .where((id) => !id.startsWith('legacy_'))
                .toList()
              ..sort())
          : <String>[];
      final clear = local.recentClear;
      if (clear != null && (clear - 1) ~/ 10 + 1 == n) page['activity'] = clear;
      final content = Map.of(page)..remove('highestUnlockedLevel');
      if (n != 1) content.remove('unlockedAchievements');
      final hash = sha256
          .convert(utf8.encode(canonicalJson(content)))
          .toString();
      if (_acknowledged[n] == hash) continue;
      final item = <String, Object?>{'chapter': n, 'progression': page};
      final bytes = utf8.encode(jsonEncode(item)).length + 1;
      if (batch.length >= batchChapters || size + bytes > batchBytes) {
        await flush();
      }
      batch.add(item);
      pending[n] = hash;
      size += bytes;
    }
    await flush();
    final merged = SessionProgress();
    local.apply(merged);
    var after = _revision;
    while (true) {
      final result = await _post(http, uid, {
        'schemaVersion': 2,
        'after': after,
        'limit': batchChapters,
        'byteLimit': batchBytes,
      });
      final highest = readInt(result['highest'], 1, LevelConfig.maxId);
      final revision = readInt(result['revision'], after, 9007199254740991);
      final changes = result['pages'] as List;
      if (changes.length > batchChapters ||
          (changes.isEmpty && revision > after)) {
        throw const FormatException('Invalid page cursor');
      }
      CampaignData decode(Json page) => CampaignData.fromJson({
        'campaignVersion': 2,
        'highestUnlockedLevel': highest,
        'unlockedAchievements': result['badges'],
        if (result['legacyStats'] != null) 'legacyStats': result['legacyStats'],
        'claimedMilestoneChests': const [],
        'levels': const <String, Object?>{},
        'generated': const <String, Object?>{},
        ...page,
      });
      decode({}).apply(merged);
      for (final row in changes) {
        final data = readObject(row);
        after = readInt(data['revision'], after + 1, revision);
        final part = decode(readObject(data['page']));
        if (part.ids.any((i) => (i - 1) ~/ 10 + 1 != data['chapter'])) {
          throw const FormatException('Campaign page mismatch');
        }
        part.apply(merged);
      }
      if (after == revision) break;
    }
    final result = CampaignData.capture(merged);
    _revision = after;
    return result;
  }

  Future<Json> _post(HttpClient http, String uid, Json requestData) async {
    final url = endpoint;
    if (url == null || currentUid() != uid) {
      throw const HttpException('Campaign sync unavailable');
    }
    return (() async {
      final token = await tokenFor(uid);
      if (token == null || currentUid() != uid) {
        throw const HttpException('Campaign account unavailable');
      }
      final request = await http.postUrl(url);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.write(jsonEncode(requestData));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw const HttpException('PC campaign sync failed');
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > batchBytes) {
          throw const FormatException('Campaign response too large');
        }
        bytes.addAll(chunk);
      }
      if (currentUid() != uid) {
        throw const HttpException('Campaign account changed');
      }
      final result = readObject(jsonDecode(utf8.decode(bytes)));
      if (result['schemaVersion'] != 2) {
        throw const FormatException('Unknown cloud save version');
      }
      return result;
    })().timeout(timeout);
  }
}
