import 'dart:convert';
import 'dart:io';

import '../models/mflip_save_data.dart';
import 'cloud_sync_service.dart';

final class HttpCampaignRepository implements CampaignCloudRepository {
  const HttpCampaignRepository(
    this.endpoint,
    this.tokenFor,
    this.currentUid, {
    this.timeout = const Duration(seconds: 12),
  });

  final Uri? endpoint;
  final Future<String?> Function(String uid) tokenFor;
  final String? Function() currentUid;
  final Duration timeout;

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
    final url = endpoint;
    if (url == null || currentUid() != uid) {
      throw const HttpException('PC campaign sync unavailable');
    }
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      return await (() async {
        final token = await tokenFor(uid);
        if (token == null || currentUid() != uid) {
          throw const HttpException('Campaign account unavailable');
        }
        final request = await http.postUrl(url);
        request.followRedirects = false;
        request.headers.contentType = ContentType.json;
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.write(
          jsonEncode({'schemaVersion': 1, 'progression': local.toJson()}),
        );
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw const HttpException('PC campaign sync failed');
        }
        final bytes = <int>[];
        await for (final chunk in response) {
          if (bytes.length + chunk.length > 65536) {
            throw const FormatException('Campaign response too large');
          }
          bytes.addAll(chunk);
        }
        if (currentUid() != uid) {
          throw const HttpException('Campaign account changed');
        }
        final result = readObject(jsonDecode(utf8.decode(bytes)));
        if (result['schemaVersion'] != 1) {
          throw const FormatException('Unknown cloud save version');
        }
        return CampaignData.fromJson(readObject(result['progression']));
      })().timeout(timeout);
    } finally {
      http.close(force: true);
    }
  }
}
