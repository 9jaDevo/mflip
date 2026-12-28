import '../models/level_config.dart';
import '../models/vault_slot.dart';

enum Booster {
  flash(3, 100, 'Flash Peek'),
  extraMoves(4, 200, 'Extra Moves'),
  magnet(6, 220, 'Relic Magnet'),
  bossShield(10, 250, 'Boss Shield'),
  wildcard(12, 300, 'Wildcard');

  const Booster(this.unlock, this.coins, this.label);
  final int unlock, coins;
  final String label;
}

const keyInterval = Duration(minutes: 25);
typedef KeyClock = ({int keys, DateTime? since});

KeyClock refillElapsedKeys(int keys, int max, DateTime? since, DateTime now) {
  if (keys >= max) return (keys: max, since: null);
  if (since == null) return (keys: keys, since: now);
  final gained = now.difference(since).inMinutes ~/ keyInterval.inMinutes;
  if (gained <= 0) return (keys: keys, since: since);
  if (keys + gained >= max) return (keys: max, since: null);
  return (keys: keys + gained, since: since.add(keyInterval * gained));
}

int utcDay(DateTime value) {
  final date = value.toUtc();
  return date.year * 10000 + date.month * 100 + date.day;
}

final class DailyVault {
  DailyVault(DateTime now)
    : seed = utcDay(now),
      rotation = now.toUtc().difference(DateTime.utc(1970)).inDays % 3;
  final int seed, rotation;
  LevelConfig get level => LevelConfig(
    levelId: 100,
    mode: RunMode.daily,
    chapter: 1,
    rows: 4,
    cols: 6,
    moves: 26,
    timerSec: 120,
    tremor: rotation == 2,
    modifiers: switch (rotation) {
      0 => {8: SlotModifier.chained, 15: SlotModifier.chained},
      1 => {
        4: SlotModifier.frost,
        13: SlotModifier.frost,
        19: SlotModifier.frost,
      },
      _ => {},
    },
  );
}

bool notificationEligible(int unlockedLevel, bool consent) =>
    unlockedLevel >= 3 && consent;
