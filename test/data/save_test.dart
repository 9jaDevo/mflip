import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/cloud/cloud_sync_service.dart';
import 'package:mflip/data/local/atomic_save_repository.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/engine/progression/session_progress.dart';

final _now = DateTime.utc(2026, 12, 21);
final _levels = LevelConfig.decodeList(
  File('assets/levels/levels_1_to_20.json').readAsStringSync(),
);

MFlipSave _save(int coins, {Json? run}) {
  final p = SessionProgress()
    ..restoreLocal(
      coins: coins,
      keys: 5,
      streak: 0,
      boosters: {},
      keysUntil: null,
      rewardIds: {},
    );
  return MFlipSave.capture(p, createdAt: _now, writtenAt: _now, run: run);
}

GameStateMachine _run(int id, {bool assist = false}) {
  final g = GameStateMachine(
    _levels[id - 1],
    seed: 41,
    runId: 'test-run-$id',
    assistMode: assist,
  );
  g.onPeekComplete(g.start().whereType<InitialPeekStarted>().single.cue);
  return g;
}

List<GameEvent> _match(GameStateMachine g, {SlotModifier? modifier}) {
  final slots = g.board.slots;
  final first = slots.firstWhere(
    (s) =>
        g.board.canReveal(s.slotId) &&
        (modifier == null || s.modifier == modifier) &&
        slots.any(
          (b) =>
              b.slotId != s.slotId &&
              b.relicId == s.relicId &&
              g.board.canReveal(b.slotId),
        ),
  );
  final second = slots.firstWhere(
    (s) => s.slotId != first.slotId && s.relicId == first.relicId,
  );
  CardRevealed flip(int slot) {
    if (g.board.slots[slot].modifier == SlotModifier.frost) g.tapSlot(slot);
    return g.tapSlot(slot).single as CardRevealed;
  }

  g.onFlip1Complete(flip(first.slotId).cue);
  return g.onFlip2Complete(flip(second.slotId).cue);
}

void main() {
  test(
    'reserved profile and streak fields round-trip without activating features',
    () {
      final p = SessionProgress();
      final saved = MFlipSave.capture(
        p,
        createdAt: _now,
        writtenAt: _now,
        assist: true,
        displayName: 'Tester',
        identity: (uid: 'test-player', provider: 'anonymous'),
        metadata: SaveMetadata(
          gamerscore: 20,
          title: (id: 'test', label: 'Title', expiresAtUtc: _now),
          lastKeyRegen: _now,
          dailyStreak: 2,
          lastDailyClaim: _now,
          lastDailyChallenge: _now,
        ),
      );
      final decoded = MFlipSave.decode(saved.encode());
      expect(decoded.encode(), saved.encode());
      expect(decoded.assist, isTrue);
      expect(decoded.metadata.title?.id, 'test');
      expect(decoded.metadata.dailyStreak, 2);
      expect(decoded.restoreProgress().vaultKeys, 5);
    },
  );

  test('canonical round-trip and checksum tamper detection', () {
    final save = _save(500, run: _run(6).checkpoint());
    expect(MFlipSave.decode(save.encode()).encode(), save.encode());
    final changed = save.encode().replaceFirst(
      '"vaultCoins":500',
      '"vaultCoins":501',
    );
    expect(() => MFlipSave.decode(changed), throwsFormatException);
    final json = readObject(jsonDecode(save.encode()));
    expect(json['schemaVersion'], 2);
  });

  group('atomic files', () {
    late Directory dir;
    late AtomicSaveRepository repo;
    File file([String suffix = '']) =>
        File('${dir.path}/mflip_save.json$suffix');
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mflip_save_test');
      repo = AtomicSaveRepository(dir);
    });
    tearDown(() async => dir.delete(recursive: true));

    test('concurrent writes preserve last two complete snapshots', () async {
      await Future.wait([
        for (var i = 0; i < 12; i++) repo.write(_save(500 + i)),
      ]);
      expect((await repo.load())!.restoreProgress().coins, 511);
      expect(
        MFlipSave.decode(
          await file('.bak').readAsString(),
        ).restoreProgress().coins,
        510,
      );
    });
    test(
      'backup recovery repairs truncated primary and ignores stale temp',
      () async {
        await repo.write(_save(500));
        await repo.write(_save(600));
        await file().writeAsString('{"schemaVersion":1,');
        await file('.tmp').writeAsString(_save(900).encode());
        expect((await repo.load())!.restoreProgress().coins, 500);
        expect(
          MFlipSave.decode(await file().readAsString()).restoreProgress().coins,
          500,
        );
      },
    );
    test(
      'writing over corrupt primary preserves the only valid backup',
      () async {
        await repo.write(_save(500));
        await repo.write(_save(600));
        await file().writeAsBytes([255, 255, 0]);
        await repo.write(_save(700));
        expect(
          MFlipSave.decode(
            await file('.bak').readAsString(),
          ).restoreProgress().coins,
          500,
        );
        expect((await repo.load())!.restoreProgress().coins, 700);
      },
    );
  });

  test(
    'Level 6 restores all slot payloads, first pick, frozen timer and Flash count',
    () {
      final g = _run(6);
      for (var i = 0; i < 3; i++) {
        _match(g);
      }
      final next = g.board.slots.firstWhere((s) => g.board.canReveal(s.slotId));
      g.onFlip1Complete((g.tapSlot(next.slotId).single as CardRevealed).cue);
      g.flashPeek();
      g.advanceTime(const Duration(milliseconds: 412));
      final decoded = MFlipSave.decode(
        _save(500, run: g.checkpoint()).encode(),
      );
      final restored = GameStateMachine.restore(g.level, decoded.run!);
      expect(restored.phase, GamePhase.awaitingSecondPick);
      expect(restored.tapSlot(next.slotId), isEmpty);
      expect(restored.timeRemaining, g.timeRemaining);
      expect(restored.checkpoint(), g.checkpoint());
      expect(restored.checkpoint()!['flashUsesThisLevel'], 1);
    },
  );
  test(
    'pending boss swap restarts with original targets and subsequent RNG',
    () {
      final g = _run(10);
      for (var i = 0; i < 3; i++) {
        _match(g);
      }
      final r = GameStateMachine.restore(g.level, g.checkpoint()!);
      void settle(GameStateMachine run, BossTelegraphStarted warning) {
        final swap =
            run.onBossTelegraphComplete(warning.cue).single as BossSwapStarted;
        expect(
          run.onBossSwapComplete(swap.cue).last,
          isA<BoardReconcileRequired>(),
        );
        expect(run.onBossSwapComplete(swap.cue), isEmpty);
      }

      final restored = r.resume().single as BossTelegraphStarted;
      expect(restored.targets, g.checkpoint()!['swapTargets']);
      settle(r, restored);
      final after = GameStateMachine.restore(r.level, r.checkpoint()!);
      List<GameEvent> events = [];
      List<GameEvent> replay = [];
      for (var i = 0; i < 3; i++) {
        events = _match(r);
        replay = _match(after);
      }
      expect(
        events.whereType<BossTelegraphStarted>().single.targets,
        replay.whereType<BossTelegraphStarted>().single.targets,
      );
      expect(r.checkpoint(), after.checkpoint());
    },
  );
  test('settled Tremor cannot trigger again after reloading at halfway', () {
    final g = _run(9);
    final events = [for (var i = 0; i < 5; i++) ..._match(g)];
    final warning = events.whereType<BossTelegraphStarted>().single;
    final swap =
        g.onBossTelegraphComplete(warning.cue).single as BossSwapStarted;
    g.onBossSwapComplete(swap.cue);
    final restored = GameStateMachine.restore(g.level, g.checkpoint()!);
    while (!restored.board.isCleared) {
      expect(_match(restored).whereType<BossTelegraphStarted>(), isEmpty);
    }
  });
  test('gold, clear and chest settlement remain idempotent after relaunch', () {
    final p = SessionProgress();
    for (final level in _levels.take(6)) {
      p.complete(
        level,
        const LevelWon(3, 1000, 100),
        runId: 'clear-${level.levelId}',
      );
    }
    final g = _run(7);
    final award = _match(
      g,
      modifier: SlotModifier.golden,
    ).whereType<GoldenPairAwarded>().single;
    p.awardGolden(award, runId: g.runId);
    p.claim(3, _now);
    final data = MFlipSave.decode(
      MFlipSave.capture(
        p,
        createdAt: _now,
        writtenAt: _now,
        run: g.checkpoint(),
      ).encode(),
    );
    final r = data.restoreProgress();
    final restored = GameStateMachine.restore(g.level, data.run!);
    r.awardGolden(GoldenPairAwarded(), runId: restored.runId);
    expect(restored.goldCoins, 75);
    expect(r.claim(3, _now), isNull);
    expect(
      r.complete(_levels.first, const LevelWon(3, 1000, 100), runId: 'clear-1'),
      0,
    );
    expect(r.coins, p.coins);
    expect(r.boosterCount(Booster.flash), 1);
    expect(r.unlimitedKeysUntilUtc, _now.add(const Duration(minutes: 15)));
    expect(r.current, 7);
  });

  test(
    'merge keeps best comparable results across devices and is deterministic',
    () {
      final a = SessionProgress(), b = SessionProgress();
      for (final level in _levels.take(11)) {
        a.complete(
          level,
          const LevelWon(1, 1200, 50),
          elapsed: const Duration(seconds: 25),
        );
      }
      for (final level in _levels.take(9)) {
        b.complete(
          level,
          const LevelWon(3, 900, 100),
          elapsed: const Duration(seconds: 20),
        );
      }
      b.complete(_levels[7], const LevelWon(3, 5000, 100), ranked: false);
      b.claim(7, _now);
      a.claim(3, _now);
      final left = CampaignData.capture(a), right = CampaignData.capture(b);
      final merged = left.merge(right);
      expect(
        canonicalJson(merged.toJson()),
        canonicalJson(right.merge(left).toJson()),
      );
      expect(merged.highest, 12);
      expect(merged.ranked[8], (
        ranked: true,
        stars: 3,
        bestScore: 1200,
        bestTimeMicros: 20000000,
      ));
      expect(merged.unranked[8]?.bestScore, 5000);
      expect(merged.claims, {3, 7});
      final coins = a.coins;
      merged.apply(a);
      expect(a.coins, coins);
      expect(a.claim(7, _now), isNull);
    },
  );

  test(
    'offline startup, retry and delayed response preserve newer local state',
    () async {
      final p = SaveSession(null, null, clock: () => _now);
      final auth = _Auth();
      final cloud = _Cloud();
      p.cloud = CloudSyncService(auth, cloud);
      await p.sync();
      expect(p.identity, isNull);
      p.progress.complete(_levels.first, const LevelWon(3, 1200, 100));
      auth.online = true;
      final sync = p.sync();
      await cloud.entered.future;
      p.progress.complete(_levels[1], const LevelWon(3, 1200, 100));
      final checkpoint = _run(3).checkpoint();
      p.activeRun = checkpoint;
      cloud.response.complete(CampaignData.capture(SessionProgress()));
      await sync;
      expect(p.identity?.uid, 'uid');
      expect(p.progress.current, 3);
      expect(p.progress.coins, 700);
      expect(p.activeRun, same(checkpoint));
      await p.sync();
      expect(cloud.uploads.last.highest, 3);
      p.identity = (uid: 'different-user', provider: 'anonymous');
      final count = cloud.uploads.length;
      await p.sync(refresh: true);
      expect(cloud.uploads.length, count);
    },
  );
}

final class _Auth implements PlayerAuth {
  bool online = false;
  @override
  Future<PlayerIdentity?> authenticate() async {
    if (!online) throw const SocketException('Offline');
    return (uid: 'uid', provider: 'anonymous');
  }

  @override
  Future<PlayerIdentity> link(AccountLinkRequest request) async =>
      throw UnimplementedError();
}

final class _Cloud implements CampaignCloudRepository {
  final entered = Completer<void>();
  final response = Completer<CampaignData>();
  final uploads = <CampaignData>[];
  @override
  Future<CampaignData> merge(String uid, CampaignData local) async {
    uploads.add(local);
    if (!entered.isCompleted) entered.complete();
    final remote = await response.future;
    return local.merge(remote);
  }
}
