import 'engine/models/level_config.dart';
import 'engine/models/vault_slot.dart';

LevelConfig eventLevel(int seed) => LevelConfig(
  levelId: 1,
  chapter: 1,
  rows: 3,
  cols: 4,
  rules: 2,
  canonicalSeed: seed,
  moves: 20,
  timerSec: 75,
  peekSec: 4,
  mode: RunMode.challenge,
  modifiers: const {5: SlotModifier.frost},
  boss: const BossConfig(
    id: 'runic_sentinel',
    name: 'Runic Sentinel',
    swapSlots: 2,
    swapEveryMoves: 4,
    telegraphMs: 1500,
  ),
);
