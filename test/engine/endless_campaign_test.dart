import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/adaptive/performance_history.dart';
import 'package:mflip/engine/campaign/level_generator.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/engine/retention/retention_rules.dart';

void check(bool ok, int id) {
  if (!ok) throw StateError('Invalid generated level $id');
}

GameStateMachine open(
  LevelConfig level, {
  int heat = 0,
  bool auto = true,
  String attempt = 'qa',
}) {
  final run = GameStateMachine(
    level,
    seed: level.canonicalSeed ?? 123,
    runId: attempt,
    seedHeat: heat,
    autoPair: auto,
  );
  run.onPeekComplete(run.start().whereType<InitialPeekStarted>().single.cue);
  return run;
}

void main() {
  final gen = LevelGenerator();
  test(
    '50000 distinct v2 levels, all bands, bounded cache, canonical server vectors and fallback',
    () {
      final sizes = <int>{};
      final waves = <Difficulty, int>{};
      for (int i = 1; i <= 50000; i++) {
        final id = i <= 25000 ? i : LevelConfig.maxId - (50000 - i) * 60493;
        final level = gen.resolve(id);
        final repeat = gen.generate(id);
        final (lo, hi) = LevelGenerator.bounds(id);
        check(
          level.activeSlots.isEven &&
              level.activeSlots >= lo &&
              level.activeSlots <= hi &&
              level.isBoss == (id % 5 == 0) &&
              jsonEncode(level.toJson()) == jsonEncode(repeat.toJson()),
          id,
        );
        sizes.add(level.activeSlots);
        waves.update(
          LevelGenerator.difficulty(id),
          (v) => v + 1,
          ifAbsent: () => 1,
        );
        final board = open(level).board;
        final counts = <int, int>{};
        for (final slot in board.slots) {
          counts.update(slot.relicId.index, (n) => n + 1, ifAbsent: () => 1);
          check(board.column(slot.slotId) < level.cols, id);
        }
        check(
          counts.values.every((n) => n == 2) &&
              !board.canReveal(level.activeSlots),
          id,
        );
      }
      expect(gen.cached, 32);
      expect(sizes, unorderedEquals([6, 8, 10, 12, 14, 16, 18, 20, 22, 24]));
      expect(() => gen.resolve(2147483648), throwsRangeError);
      var tries = 0;
      final fallback = gen.generate(
        6,
        accept: (level) {
          tries++;
          return false;
        },
      );
      expect(tries, 8);
      expect(fallback.modifiers, isEmpty);
      final vectors =
          jsonDecode(File('test/fixtures/campaign_v2.json').readAsStringSync())
              as List;
      for (final row in vectors) {
        expect(
          gen.resolve((row as Map<String, Object?>)['levelId'] as int).toJson(),
          row,
        );
      }
      // ignore: avoid_print
      print('50000 levels $waves');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    '10000 unique canonical boards clear with 3 stars, input locks, Heat, Flash and swaps',
    () {
      int swaps = 0, flashes = 0, cracks = 0;
      final sizes = <int>{};
      for (int i = 1; i <= 10000; i++) {
        final id = i <= 5000 || i == 10000
            ? i
            : LevelConfig.maxId - (9999 - i) * 32173;
        final level = gen.resolve(id);
        final run = open(level, heat: i % 4);
        sizes.add(level.activeSlots);
        final hp = run.maxBossHp;
        for (int j = 0; j < 12 && !run.board.isCleared; j++) {
          if (j == 1 && i % 3 == 0) {
            final before = run.board;
            final cue = (run.flashPeek().single as FlashPeekStarted).cue;
            check(run.tapSlot(0).isEmpty, id);
            final reconcile =
                run.onFlashComplete(cue).last as BoardReconcileRequired;
            check(identical(reconcile.snapshot, before), id);
            flashes++;
          }
          final b = run.board;
          final a = b.slots.firstWhere(
            (s) =>
                b.canReveal(s.slotId) &&
                b.slots.any(
                  (t) =>
                      s.slotId != t.slotId &&
                      t.relicId == s.relicId &&
                      b.canReveal(t.slotId),
                ),
          );
          final other = b.slots.firstWhere(
            (t) => t.slotId != a.slotId && t.relicId == a.relicId,
          );
          AnimationCue pick(int index) {
            if (run.board.slots[index].modifier == SlotModifier.frost) {
              run.tapSlot(index);
              cracks++;
            }
            final cue = (run.tapSlot(index).single as CardRevealed).cue;
            check(run.tapSlot(index).isEmpty, id);
            return cue;
          }

          run.advanceTime(const Duration(seconds: 2));
          run.onFlip1Complete(pick(a.slotId));
          final events = run.onFlip2Complete(pick(other.slotId));
          if (hp > 0) check(run.bossHp == hp - run.board.pairsMatched, id);
          if (run.phase == GamePhase.bossTurn) {
            final warn = events.whereType<BossTelegraphStarted>().single;
            check(
              warn.targets.every(run.board.canReveal) &&
                  run.flashPeek().isEmpty,
              id,
            );
            final arc =
                run.onBossTelegraphComplete(warn.cue).single as BossSwapStarted;
            final result = run.onBossSwapComplete(arc.cue);
            check(
              identical(
                    (result.last as BoardReconcileRequired).snapshot,
                    run.board,
                  ) &&
                  run.onBossSwapComplete(arc.cue).isEmpty,
              id,
            );
            swaps++;
          }
          if (run.board.isCleared) {
            check(events.whereType<LevelWon>().single.stars == 3, id);
          }
        }
        check(run.board.isCleared && run.phase == GamePhase.levelComplete, id);
      }
      expect(sizes.length, 10);
      expect(swaps, greaterThan(1000));
      expect(cracks, greaterThan(500));
      // ignore: avoid_print
      print('10000 solved $swaps swaps $flashes Flash $cracks frost');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Daily and campaign 100 are independent, practice and assistance never rank',
    () {
      final daily = open(DailyVault(DateTime.utc(2026, 12, 21)).level);
      final campaign = open(gen.resolve(100));
      for (final run in [daily, campaign]) {
        run.tapSlot(
          run.board.slots
              .firstWhere((s) => s.modifier == SlotModifier.none)
              .slotId,
        );
        expect(run.dailyTaps.isNotEmpty, run.level.daily);
      }
      expect(daily.ranked, isFalse);
      expect(campaign.ranked, isTrue);
      final history = PerformanceHistory();
      for (var n = 1; n <= 24; n++) {
        final run = open(gen.resolve(10), attempt: 'try$n');
        history.finish(run, won: false);
        history.finish(run, won: false);
        expect(history.failures(10), n);
        expect(
          history.offer(10),
          n >= 5
              ? Assistance.full
              : n == 4
              ? Assistance.moves
              : n == 3
              ? Assistance.peek
              : Assistance.none,
        );
      }
      expect(history.length, 20);
      expect(PerformanceHistory(history.toJson()).bias, -1);
      final practice = gen.generate(100, practiceBias: history.bias);
      expect(open(practice).ranked, isFalse);
      final progress = SessionProgress();
      expect(progress.complete(practice, const LevelWon(3, 200, 100)), 0);
      expect(progress.coins, 500);
      expect(progress.current, 1);
      for (final choice in Assistance.values.skip(1)) {
        final run = open(PerformanceHistory.assist(gen.resolve(11), choice));
        expect(run.ranked, isFalse);
        final snapshot = run.checkpoint()!;
        final restored = GameStateMachine.restore(
          LevelConfig.fromJson(snapshot['config']! as Map<String, Object?>),
          snapshot,
        );
        expect(restored.level.assistance, choice);
        expect(restored.ranked, isFalse);
      }
    },
  );

  test(
    'logical first clear, assisted upgrade, no replay, no extra golden or unlimited keys',
    () {
      final p = SessionProgress()
        ..mergeCampaign(
          highest: 21,
          ranked: {},
          unranked: {},
          claims: {},
          achievements: {},
        );
      final level = gen.resolve(21);
      expect(p.complete(level, const LevelWon(1, 100, 50), ranked: false), 10);
      expect(p.qualifiedStars(21), 0);
      expect(p.complete(level, const LevelWon(3, 700, 100)), 10);
      expect(p.complete(level, const LevelWon(3, 700, 100)), 0);
      expect(p.awardGolden(GoldenPairAwarded(), levelId: 21), 0);
      for (int i = 22; i <= 30; i++) {
        final c = gen.resolve(i);
        p.complete(c, const LevelWon(3, 700, 100), runId: '$i');
        expect(p.complete(c, const LevelWon(3, 700, 100), runId: 'again$i'), 0);
        p.claim(i, DateTime.utc(2026));
        expect(p.claim(i, DateTime.utc(2026)), isNull);
      }
      expect(p.perfectEvidence, {21, 22, 23});
      expect(p.coins, 840);
      expect(p.unlimitedKeysUntilUtc, isNull);
      expect(p.boosterCount(Booster.flash), 0);
    },
  );
}
