// Opt-in Windows host benchmark. No provider traffic or real player data.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/cloud/http_campaign_repository.dart';
import 'package:mflip/data/local/atomic_save_repository.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/saga_map/saga_map_screen.dart';

final date = DateTime.utc(2026);
final generator = LevelGenerator();
final times = <String, List<int>>{};
Future<void> measure(String label, Future<void> Function() action) async {
  final clock = Stopwatch()..start();
  await action();
  (times[label] ??= []).add(clock.elapsedMicroseconds);
}

void report(int count) {
  for (final entry in times.entries) {
    final v = entry.value..sort();
    print(
      '$count ${entry.key} n=${v.length} medianMs=${v[v.length ~/ 2] / 1000} maxMs=${v.last / 1000}',
    );
  }
  times.clear();
}

void memory(int count, String phase) =>
    print('$count $phase RSS=${ProcessInfo.currentRss ~/ 1048576}MiB');
SessionProgress populated(int count) {
  final p = SessionProgress();
  for (int i = 1; i <= count; i++) {
    final id = i.toRadixString(16).padLeft(32, '0');
    p.beginAttempt(i, id);
    p.complete(
      generator.resolve(i),
      LevelWon(1 + i % 3, 1200, 0),
      runId: id,
      elapsed: const Duration(seconds: 34),
    );
    p.finishEnergy(id, date, won: true, boss: i % 5 == 0);
    p.claim(i, date);
  }
  return p;
}

// Simulate revision pages on loopback. Real transactions are tested in Node.
Future<void> exchange(int count, SessionProgress p) async {
  final old = HttpOverrides.current;
  HttpOverrides.global = null;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  int requests = 0, uploads = 0, revision = 0, up = 0, down = 0;
  final rows = <int, Json>{};
  final subscription = server.listen((r) async {
    requests++;
    final body = await utf8.decoder.bind(r).join();
    final obj = readObject(jsonDecode(body));
    if (body.length > up) up = body.length;
    final reply = <String, Object?>{'schemaVersion': 2};
    if (obj['after'] == null) {
      uploads++;
      for (final item in (obj['batch'] as List? ?? [obj]).cast<Json>()) {
        final page = readObject(item['progression']);
        final n = item['chapter']! as int;
        rows.remove(n);
        rows[n] = {
          'chapter': n,
          'revision': ++revision,
          'page': <String, Object?>{
            for (final key in ['levels', 'generated', 'claimedMilestoneChests'])
              key: page[key],
          },
        };
      }
    } else {
      reply.addAll({
        'revision': revision,
        'highest': count + 1,
        'badges': <String>[],
        'pages': rows.values
            .where((row) => (row['revision']! as int) > (obj['after']! as int))
            .take(obj['limit']! as int)
            .toList(),
      });
    }
    final text = jsonEncode(reply);
    if (text.length > down) down = text.length;
    r.response.write(text);
    await r.response.close();
  });
  try {
    for (int trial = 0; trial < 3; trial++) {
      rows.clear();
      revision = 0;
      final client = HttpCampaignRepository(
        Uri.parse('http://127.0.0.1:${server.port}/campaign-sync'),
        (_) async => 'test',
        () => 'qa',
      );
      for (final kind in ['initial', 'idle', 'oneLevel']) {
        if (kind == 'oneLevel') {
          p.complete(
            generator.resolve(count),
            LevelWon(3, 3000 + trial, 0),
            runId: 'sync-$trial',
          );
        }
        requests = uploads = up = down = 0;
        await measure(kind, () async {
          final result = await client.merge('qa', CampaignData.capture(p));
          expect(result.highest, count + 1);
        });
        if (trial == 0) {
          print(
            '$count $kind requests=$requests posts=$uploads maxUpload=$up maxReply=$down',
          );
        }
        expect(
          requests,
          kind == 'initial'
              ? 2 * ((count + 319) ~/ 320)
              : kind == 'idle'
              ? 1
              : 2,
        );
        expect(up, lessThanOrEqualTo(61440));
        expect(down, lessThanOrEqualTo(61440));
      }
    }
  } finally {
    await subscription.cancel();
    await server.close(force: true);
    HttpOverrides.global = old;
  }
}

void main() {
  for (final count in [100, 1000, 10000]) {
    test(
      'durability and transport $count',
      () async {
        final p = populated(count);
        memory(count, 'populated');
        final dir = await Directory.systemTemp.createTemp('mflip-scale-');
        addTearDown(() => dir.delete(recursive: true));
        final repo = AtomicSaveRepository(dir);
        Future<void> write(String kind, int step) async {
          late MFlipSave save;
          await measure(kind, () async {
            final clock = Stopwatch()..start();
            save = MFlipSave.capture(
              p,
              createdAt: date,
              writtenAt: date,
              run: {'step': step},
            );
            (times['$kind.capture'] ??= []).add(clock.elapsedMicroseconds);
            await measure('$kind.write', () => repo.write(save));
          });
        }

        await write('initialLocal', 0);
        for (int step = 1; step <= 7; step++) {
          p.beginAttempt(count + step, 'receipt-$step');
          await write('receipt', step);
          p.complete(
            generator.resolve(count),
            LevelWon(3, 2000 + step, 0),
            runId: 'score-$step',
          );
          await write('level', step);
          await write('checkpoint', step);
        }
        for (int i = 0; i < 5; i++) {
          late SessionProgress restored;
          await measure('cold', () async {
            restored = (await AtomicSaveRepository(
              dir,
            ).load())!.restoreProgress();
          });
          final actual = restored.settledRewards, expected = p.settledRewards;
          expect(actual.length, expected.length);
          expect(actual.containsAll(expected), isTrue);
          expect(restored.coins, p.coins);
          expect(restored.standardV2[count]?.bestScore, 2007);
        }
        final files = dir.listSync().whereType<File>();
        print(
          '$count files=${files.length} bytes=${files.fold<int>(0, (n, f) => n + f.lengthSync())}',
        );
        memory(count, 'restored');
        await exchange(count, p);
        memory(count, 'synced');
        report(count);
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
    testWidgets('map $count', (tester) async {
      final p = populated(count);
      final levels = LevelConfig.decodeList(
        File('assets/levels/levels_1_to_20.json').readAsStringSync(),
      );
      for (int i = 0; i < 5; i++) {
        await measure('map', () async {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(i),
              home: SagaMapScreen(progress: p, levels: levels),
            ),
          );
          await tester.pump();
        });
        for (final label in ['Previous chapter', 'Current level']) {
          await measure(label, () async {
            await tester.tap(find.byTooltip(label));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            await tester.pump();
          });
        }
        expect(find.byKey(ValueKey('node-${count + 1}')), findsOneWidget);
      }
      memory(count, 'map');
      report(count);
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
