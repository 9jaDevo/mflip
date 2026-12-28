import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/fsm/game_state_machine.dart';
import 'package:mflip/engine/models/game_events.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/vault_slot.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/engine/retention/retention_rules.dart' hide Booster;
import 'package:mflip/services/notifications/retention_notifications.dart';

LevelConfig level(int id) => LevelConfig(
  levelId: id,
  chapter: 1,
  rows: 2,
  cols: 3,
  moves: 10,
  timerSec: 45,
);

void open(GameStateMachine run) =>
    run.onPeekComplete(run.start().whereType<InitialPeekStarted>().single.cue);

List<GameEvent> pair(GameStateMachine run, int first, int second) {
  run.onFlip1Complete(run.tapSlot(first).whereType<CardRevealed>().single.cue);
  return run.onFlip2Complete(
    run.tapSlot(second).whereType<CardRevealed>().single.cue,
  );
}

class Scheduler implements LocalReminderScheduler {
  List<Reminder> reminders = [];
  @override
  Future<void> replaceRetentionReminders(List<Reminder> reminders) async =>
      this.reminders = reminders;
}

void main() {
  test(
    'offline key regeneration, once-only failure, unlimited and boss refill',
    () {
      final now = DateTime.utc(2026, 12, 22);
      final p = SessionProgress();
      p.finishEnergy('lost', now, won: false);
      p.finishEnergy('lost', now, won: false);
      expect(p.vaultKeys, 4);
      p.regenerateKeys(now.add(const Duration(minutes: 24)), 5);
      expect(p.vaultKeys, 4);
      p.regenerateKeys(now.add(const Duration(minutes: 25)), 5);
      expect(p.vaultKeys, 5);
      p.finishEnergy('unlimited', now, won: false, unlimited: true);
      expect(p.vaultKeys, 5);
      p.regenerateKeys(now, 7);
      p.finishEnergy('boss', now, won: true, boss: true);
      expect(p.vaultKeys, 7);
    },
  );

  test(
    'heat accrues on first tries and a continued loss cannot restart it',
    () {
      final p = SessionProgress();
      expect(p.beginAttempt(1, 'one'), 0);
      p.complete(level(1), const LevelWon(3, 900, 100), runId: 'one');
      expect(p.beginAttempt(2, 'two'), 1);
      p.complete(level(2), const LevelWon(3, 900, 100), runId: 'two');
      expect(p.beginAttempt(3, 'three'), 2);
      p.complete(level(3), const LevelWon(3, 900, 100), runId: 'three');
      expect(p.beginAttempt(4, 'four'), 3);
      p.breakHeat('four');
      p.complete(level(4), const LevelWon(3, 900, 100), runId: 'four');
      expect(p.winStreakCount, 0);
      p.beginAttempt(1, 'replay');
      p.complete(level(1), const LevelWon(3, 900, 100), runId: 'replay');
      expect(p.winStreakCount, 0);
    },
  );

  test('booster prices and inventory take precedence over local coins', () {
    expect(Booster.values.map((b) => b.unlock), [3, 4, 6, 10, 12]);
    final p = SessionProgress();
    p.grantLocalItem('transfer', booster: Booster.magnet);
    p.grantLocalItem('transfer', booster: Booster.magnet);
    expect(p.spendBooster(Booster.magnet, 220), isTrue);
    expect(p.coins, 500);
    expect(p.spendBooster(Booster.magnet, 220), isTrue);
    expect(p.coins, 280);
    expect(p.spendBooster(Booster.wildcard, 300), isFalse);
    expect(p.coins, 280);
  });

  test(
    'wildcard transposes a real mate, reconciles and remains restorable',
    () {
      final cfg = level(12);
      final run = GameStateMachine(cfg, seed: 44, runId: 'wildcard');
      expect(run.armWildcard(), isTrue);
      open(run);
      final wild = run.board.slots.firstWhere(
        (s) => s.modifier == SlotModifier.wildcard,
      );
      final normal = run.board.slots.firstWhere(
        (s) => s.relicId != wild.relicId,
      );
      expect(
        pair(run, normal.slotId, wild.slotId).whereType<PairMatched>(),
        hasLength(1),
      );
      final restored = GameStateMachine.restore(cfg, run.checkpoint()!);
      expect(restored.board.pairsMatched, 1);
      expect(
        restored.board.slots.any((s) => s.modifier == SlotModifier.wildcard),
        isFalse,
      );
      expect(
        restored.useMagnet().whereType<BoardReconcileRequired>(),
        hasLength(1),
      );
      expect(restored.board.pairsMatched, 2);
    },
  );

  test(
    'shield prevents two swaps and freezes exact gameplay time across resume',
    () {
      final cfg = LevelConfig(
        levelId: 10,
        chapter: 1,
        rows: 4,
        cols: 6,
        moves: 26,
        timerSec: 120,
        boss: const BossConfig(
          id: 'runic_sentinel',
          name: 'Runic Sentinel',
          swapSlots: 2,
          swapEveryMoves: 3,
          telegraphMs: 1500,
        ),
      );
      final run = GameStateMachine(cfg, seed: 9, runId: 'shield');
      expect(run.activateShield(), isTrue);
      expect(run.activateShield(), isFalse);
      open(run);
      run.advanceTime(const Duration(seconds: 5));
      final resumed = GameStateMachine.restore(cfg, run.checkpoint()!);
      resumed.advanceTime(const Duration(seconds: 11));
      expect(resumed.timeRemaining, const Duration(seconds: 119));
      var warnings = 0;
      for (var i = 0; i < 3 * resumed.boss!.interval; i++) {
        final a = resumed.board.slots.first;
        final b = resumed.board.slots.firstWhere((b) => b.relicId != a.relicId);
        final hold = pair(
          resumed,
          a.slotId,
          b.slotId,
        ).whereType<PairMismatched>().single.cue;
        warnings += resumed
            .onMismatchHoldComplete(hold)
            .whereType<BossTelegraphStarted>()
            .length;
      }
      expect(warnings, 1);
    },
  );

  test(
    'daily seed, heat and tutorial earning 3 stars through real matches',
    () {
      final date = DateTime.utc(2026, 12, 22);
      final daily = DailyVault(date);
      expect(daily.seed, 20261222);
      expect(
        DailyVault(date.add(const Duration(hours: 12))).rotation,
        daily.rotation,
      );
      expect(daily.level.rows * daily.level.cols, 24);
      final heat = GameStateMachine(level(2), seed: 19, seedHeat: 2);
      expect(heat.board.pairsMatched, 1);
      expect(
        heat.start().whereType<InitialPeekStarted>().single.cue.duration,
        const Duration(seconds: 4),
      );
      final cfg = level(1);
      final tutorial = GameStateMachine(cfg, seed: 41, tutorial: true);
      open(tutorial);
      LevelWon? win;
      for (var i = 0; i < 3; i++) {
        final a = tutorial.tutorialTarget!;
        tutorial.onFlip1Complete(
          tutorial.tapSlot(a).whereType<CardRevealed>().single.cue,
        );
        final b = tutorial.tutorialTarget!;
        final result = tutorial.onFlip2Complete(
          tutorial.tapSlot(b).whereType<CardRevealed>().single.cue,
        );
        win = result.whereType<LevelWon>().firstOrNull;
      }
      expect(win?.stars, 3);
    },
  );

  test(
    'notification plans require consent and Level 3 and respect quiet hours',
    () async {
      final scheduler = Scheduler();
      final now = DateTime(2026, 12, 21, 20);
      await scheduleRetentionReminders(
        scheduler,
        unlockedLevel: 1,
        consent: true,
        now: now,
        keysFullUtc: now.add(const Duration(hours: 3)).toUtc(),
      );
      expect(scheduler.reminders, isEmpty);
      await scheduleRetentionReminders(
        scheduler,
        unlockedLevel: 3,
        consent: true,
        now: now,
        keysFullUtc: now.add(const Duration(hours: 3)).toUtc(),
        streakReminder: now.add(const Duration(hours: 1)),
      );
      expect(scheduler.reminders.map((r) => r.at.hour), [8, 21]);
    },
  );
}
