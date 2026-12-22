import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/cloud/http_campaign_repository.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/progression/session_progress.dart';

void main() {
  final local = CampaignData.capture(SessionProgress());

  test('PC endpoint requires HTTPS or an explicitly local QA loopback', () {
    expect(
      HttpCampaignRepository.parseEndpoint(
        'https://qa.example.test',
        localQa: false,
      )?.path,
      '/campaign-sync',
    );
    for (final url in [
      'http://127.0.0.1:8787',
      'https://user@qa.example.test',
      'https://qa.example.test/path',
      'https://qa.example.test/?x=1',
    ]) {
      expect(HttpCampaignRepository.parseEndpoint(url, localQa: false), isNull);
    }
    expect(
      HttpCampaignRepository.parseEndpoint(
        'http://127.0.0.1:8787',
        localQa: true,
      ),
      isNotNull,
    );
  });

  test('request sends only the campaign and rejects a changed UID', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = Completer<Json>();
    final release = Completer<void>();
    server.listen((request) async {
      received.complete({
        'authorization': request.headers.value('authorization'),
        'path': request.uri.path,
        'data': jsonDecode(await utf8.decoder.bind(request).join()),
      });
      await release.future;
      request.response.write(
        jsonEncode({'schemaVersion': 1, 'progression': local.toJson()}),
      );
      await request.response.close();
    });
    String uid = 'player';
    final repository = HttpCampaignRepository(
      Uri.parse('http://127.0.0.1:${server.port}/campaign-sync'),
      (_) async => 'fixture-token',
      () => uid,
    );
    final pending = repository.merge(uid, local);
    final result = expectLater(pending, throwsA(isA<HttpException>()));
    expect(await received.future, {
      'authorization': 'Bearer fixture-token',
      'path': '/campaign-sync',
      'data': {'schemaVersion': 1, 'progression': local.toJson()},
    });
    uid = 'other';
    release.complete();
    await result;
  });

  test('slow token times out and a later merge can retry', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.write(
        jsonEncode({'schemaVersion': 1, 'progression': local.toJson()}),
      );
      await request.response.close();
    });
    final token = Completer<String?>();
    var first = true;
    final repository = HttpCampaignRepository(
      Uri.parse('http://127.0.0.1:${server.port}/campaign-sync'),
      (_) async {
        if (first) {
          first = false;
          return token.future;
        }
        return 'fixture-token';
      },
      () => 'player',
      timeout: const Duration(milliseconds: 500),
    );
    await expectLater(
      repository.merge('player', local),
      throwsA(isA<TimeoutException>()),
    );
    token.complete('late-token');
    expect((await repository.merge('player', local)).toJson(), local.toJson());
  });
}
