import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/atomic_save_repository.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/profile/achievement_tracker.dart';
import 'package:mflip/features/profile/achievements.dart';

final old = LevelConfig.decodeList(
  File('assets/levels/levels_1_to_20.json').readAsStringSync(),
);
final date = DateTime.utc(2026, 12, 22);
final gen = LevelGenerator();

MFlipSave save(SessionProgress p, {Json? run}) => MFlipSave.capture(
  p,
  createdAt: date,
  writtenAt: date,
  run: run,
  identity: (uid: 'synthetic', provider: 'anonymous'),
  transactions: {'example': 'preserve'},
);
String legacy({bool completed = true}) {
  final p = SessionProgress();
  for (final l in old.take(completed ? 20 : 19)) {
    p.complete(
      l,
      const LevelWon(3, 4000, 100),
      ranked: l.levelId != 20,
      runId: 'old-${l.levelId}',
    );
  }
  p.claim(3, date);
  p.unlockAchievement(Achievement.firstFlip.id);
  final run = GameStateMachine(old[9], seed: 8100, runId: 'old-run');
  run.onPeekComplete(run.start().whereType<InitialPeekStarted>().single.cue);
  final snapshot = run.checkpoint()!
    ..remove('config')
    ..remove('mode')
    ..remove('activeMicros')
    ..remove('autoPair');
  final root = readObject(jsonDecode(save(p, run: snapshot).encode()));
  root['schemaVersion'] = 1;
  readObject(root['progression'])
    ..remove('campaignVersion')
    ..remove('generated')
    ..['highestUnlockedLevel'] = 20
    ..['currentChapter'] = 2;
  final meta = readObject(root['syncMeta'])..remove('checksumSha256');
  meta['checksumSha256'] = sha256
      .convert(utf8.encode(canonicalJson(root)))
      .toString();
  return canonicalJson(root);
}

void main() {
  test(
    'bounded journal recovers after restart, interrupted compaction and corrupt newest root',
    () async {
      final dir = await Directory.systemTemp.createTemp('mflip-journal-');
      addTearDown(() => dir.delete(recursive: true));
      File file(String suffix) => File('${dir.path}/mflip_save.json$suffix');
      final repo = AtomicSaveRepository(dir);
      final p = SessionProgress();
      for (var i = 1; i <= 100; i++) {
        p.complete(
          gen.resolve(i),
          const LevelWon(1, 500, 50),
          runId: 'first-$i',
        );
      }
      final base = save(p);
      await repo.write(base);
      final digest = base.denseHistory!.$1;
      p.beginAttempt(101, 'a');
      p.claim(93, date);
      final first = save(p);
      final before = p.coins;
      p.breakHeat('a');
      p.complete(gen.resolve(99), const LevelWon(3, 910, 0), runId: 'upgrade');
      await repo.write(first);
      expect((await repo.load())!.restoreProgress().coins, before);
      await repo.write(save(p));
      await file('.tmp').writeAsString('interrupted');
      final restored = (await AtomicSaveRepository(
        dir,
      ).load())!.restoreProgress();
      expect(restored.settledRewards.contains('first-attempt:a'), isFalse);
      expect(restored.settledRewards.containsAll(p.settledRewards), isTrue);
      expect(restored.stars(99), 3);
      expect(restored.claim(93, date), isNull);
      restored.complete(
        gen.resolve(101),
        const LevelWon(2, 900, 0),
        runId: 'next',
      );
      final next = save(restored);
      expect(next.denseHistory!.$1, digest);
      await repo.write(next);
      for (var i = 0; i < 260; i++) {
        restored.finishEnergy('receipt-$i', date, won: true);
      }
      final compact = save(restored);
      final newDigest = compact.denseHistory!.$1;
      expect(newDigest, isNot(digest));
      await file('.chapter.$newDigest.tmp').writeAsString('interrupted');
      expect((await repo.load())!.restoreProgress().stars(101), 2);
      await repo.write(compact);
      expect(
        (await repo.load())!.restoreProgress().settledRewards.contains(
          'key-result:receipt-259',
        ),
        isTrue,
      );
      await file('').writeAsString('truncated');
      final recovered = (await repo.load())!.restoreProgress();
      expect(recovered.stars(101), 2);
      expect(recovered.coins, restored.coins);
      expect(
        recovered.settledRewards.contains('key-result:receipt-259'),
        isFalse,
      );
      await repo.eraseAccount();
      expect(dir.listSync(), isEmpty);
    },
  );
  test(
    'dense history survives shared page damage and invalidates after a same-level upgrade',
    () async {
      final dir = await Directory.systemTemp.createTemp('mflip-dense-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = AtomicSaveRepository(dir);
      final p = SessionProgress();
      for (int i = 1; i <= 500; i++) {
        p.complete(
          gen.resolve(i),
          const LevelWon(1, 500, 50),
          runId: 'trial-$i',
        );
      }
      final a = save(p, run: {'step': 1});
      await repo.write(a);
      await repo.write(save(p, run: {'step': 2}));
      final page = File(
        '${dir.path}/mflip_save.json.chapter.${a.denseHistory!.$1}',
      );
      await page.writeAsString('damaged');
      final resumed = (await repo.load())!;
      expect(resumed.run!['step'], 2);
      expect(resumed.restoreProgress().coins, p.coins);
      await repo.write(save(p));
      p.complete(gen.resolve(499), const LevelWon(3, 950, 100));
      p.unlockAchievement('m_first_flip');
      p.claim(493, date);
      final b = save(p);
      expect(b.denseHistory!.$1, a.denseHistory!.$1);
      expect(b.restoreProgress().stars(499), 3);
      await repo.write(b);
      final restored = (await AtomicSaveRepository(
        dir,
      ).load())!.restoreProgress();
      expect(restored.stars(499), 3);
      expect(restored.chest(493), ChestState.claimed);
      expect(restored.achievements, contains('m_first_flip'));
      expect(restored.coins, p.coins);
      expect(restored.settledRewards, p.settledRewards);
      await File('${dir.path}/mflip_save.json').writeAsString('truncated');
      expect((await repo.load())!.restoreProgress().stars(499), 1);
      await repo.eraseAccount();
      expect(dir.listSync(), isEmpty);
    },
  );
  test(
    'legacy v1 active board stays v1, progress migrates without paying historical clears',
    () {
      final original = MFlipSave.decode(legacy());
      expect(original.legacy, isTrue);
      final progress = original.restoreProgress();
      final balance = progress.coins;
      expect(progress.current, 21);
      expect(
        MFlipSave.decode(legacy(completed: false)).restoreProgress().current,
        20,
      );
      expect(progress.boosterCount(Booster.flash), 1);
      expect(progress.chest(3), ChestState.claimed);
      expect(progress.lifetimeStars, 60);
      expect(
        progress.awardGolden(
          GoldenPairAwarded(),
          levelId: 7,
          runId: 'recovered',
        ),
        0,
      );
      expect(progress.comparableScore(gen.resolve(10)), 0);
      expect(progress.comparableScore(old[9]), 4000);
      final historical = GameStateMachine.restore(old[9], original.run!);
      expect(historical.board.slots.length, 24);
      expect(historical.maxBossHp, 12);
      expect(gen.resolve(10).activeSlots, 8);
      expect(
        progress.complete(
          gen.resolve(20),
          const LevelWon(3, 2000, 100),
          runId: 'new',
        ),
        0,
      );
      expect(progress.coins, balance);
      final restored = MFlipSave.decode(
        save(progress, run: historical.checkpoint()).encode(),
      );
      expect(restored.identity, original.identity);
      expect(restored.transactions, original.transactions);
      expect(
        restored.restoreProgress().achievements,
        contains(Achievement.firstFlip.id),
      );
      expect(restored.restoreProgress().qualifiedStars(20), 3);
    },
  );
  test(
    'interrupted v1 conversion, page corruption, backup recovery, privacy erasure',
    () async {
      final dir = await Directory.systemTemp.createTemp('mflip-10d-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = AtomicSaveRepository(dir);
      File file(String suffix) => File('${dir.path}/mflip_save.json$suffix');
      final raw = legacy();
      await file('').writeAsString(raw);
      await file('.tmp').writeAsString('{"schemaVersion":2,');
      final first = (await repo.load())!;
      final session = SaveSession(repo, first);
      await session.persist();
      expect(await file('.v1').readAsString(), raw);
      expect(await file('.bak').readAsString(), raw);
      expect((await repo.load())!.legacy, isFalse);
      await file('.bak.tmp').writeAsString('interrupted');
      session.progress.complete(
        gen.resolve(21),
        const LevelWon(2, 450, 75),
        runId: 'v2',
      );
      await session.persist();
      final balance = session.progress.coins;
      expect((await repo.load())!.restoreProgress().coins, balance);
      final page = dir.listSync().whereType<File>().singleWhere(
        (file) => file.path.contains('.chapter.'),
      );
      await page.writeAsString('corrupt');
      final fallback = (await repo.load())!;
      expect(fallback.restoreProgress().current, 21);
      expect(fallback.restoreProgress().coins, balance - 15);
      await session.persist();
      expect((await repo.load())!.restoreProgress().current, 22);
      await repo.eraseAccount();
      expect(dir.listSync(), isEmpty);
    },
  );
  test(
    'maximum chapter serializes sparsely without wrap or fake completion',
    () {
      final p = SessionProgress()
        ..mergeCampaign(
          highest: LevelConfig.maxId,
          ranked: {},
          unranked: {},
          claims: {},
          achievements: {},
        );
      final level = gen.resolve(LevelConfig.maxId);
      p.complete(level, const LevelWon(3, 1500, 100), runId: 'last');
      final json = save(p).encode();
      expect(json.length, lessThan(4096));
      final q = MFlipSave.decode(json).restoreProgress();
      expect(q.current, 2147483647);
      expect(q.currentChapter, 214748365);
      expect(q.lifetimeStars, 3);
      expect(q.claim(LevelConfig.maxId, date)?.coins, 25);
    },
  );
  test(
    'partial assistance advances campaign but cannot qualify skill evidence or duplicate grants',
    () {
      final s = SaveSession(null, null);
      final tracker = AchievementTracker(s);
      for (int i = 1; i <= 20; i++) {
        final base = gen.resolve(i);
        final config = base.variant(
          assistance: Assistance.peek,
          peekSec: base.peekSec + 1.5,
        );
        final run = GameStateMachine(
          config,
          seed: base.canonicalSeed!,
          runId: 'p$i',
        );
        final before = s.progress.coins;
        final award = s.progress.complete(
          config,
          const LevelWon(3, 600, 100),
          runId: run.runId,
        );
        expect(s.progress.coins - before, award);
        expect(
          s.progress.complete(
            base,
            const LevelWon(3, 600, 100),
            runId: run.runId,
          ),
          0,
        );
        tracker.game(run, const PairMatched(0, 1, 6, 350), 0);
        tracker.evaluate();
      }
      expect(s.progress.current, 21);
      expect(s.progress.lifetimeStars, 60);
      for (final badge in [
        Achievement.chainLegend,
        Achievement.flipChampion,
        Achievement.chapterPerfection,
        Achievement.tripleChain,
        Achievement.goldenTouch,
      ]) {
        expect(badge.unlocked(s.progress.achievements), isFalse);
      }
    },
  );
}
