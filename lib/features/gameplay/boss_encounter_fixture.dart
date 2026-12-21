import '../../engine/boss/boss_definition.dart';
import '../../engine/models/level_config.dart';

/// Narrow fixture for development builds and widget tests. The production
/// progression catalog stays at Levels 1–5 until the next phase.
LevelConfig? bossEncounterFixture(int level) {
  final boss = switch (level) {
    5 => BossDefinition.vaultMimic,
    10 => BossDefinition.runicSentinel,
    15 => BossDefinition.cobaltMimic,
    _ => null,
  };
  if (boss == null) return null;
  return LevelConfig(
    levelId: level,
    chapter: level == 15 ? 2 : 1,
    rows: 4,
    cols: level == 5 ? 4 : 6,
    moves: level == 5 ? 22 : 34,
    timerSec: level == 5 ? 95 : 130,
    boss: BossConfig(
      id: boss.id,
      name: boss.title,
      swapSlots: boss.maxTargets,
      swapEveryMoves: boss.interval,
      telegraphMs: BossDefinition.telegraphDuration.inMilliseconds,
    ),
  );
}
