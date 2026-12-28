import 'board_model.dart';
import 'relic_type.dart';

/// Pass the exact cue back after its animation. Identity distinguishes two
/// animations of the same kind, including across successive runs.
final class AnimationCue {
  AnimationCue(this.duration);

  final Duration duration;
}

enum LossReason { movesExhausted, timeExpired }

sealed class GameEvent {
  const GameEvent();
}

final class LevelInitialized extends GameEvent {
  const LevelInitialized({
    required this.levelId,
    required this.snapshot,
    required this.moves,
    required this.time,
    required this.ranked,
  });

  final int levelId;
  final BoardModel snapshot;
  final int moves;
  final Duration? time;
  final bool ranked;
}

final class InitialPeekStarted extends GameEvent {
  const InitialPeekStarted(this.cue);
  final AnimationCue cue;
}

final class InitialPeekEnded extends GameEvent {
  const InitialPeekEnded();
}

final class CardRevealed extends GameEvent {
  const CardRevealed(this.slotId, this.relicId, this.cue);
  final int slotId;
  final RelicType relicId;
  final AnimationCue cue;
}

final class PairMatched extends GameEvent {
  const PairMatched(
    this.slotA,
    this.slotB,
    this.comboStreak,
    this.pointsAwarded,
  );
  final int slotA;
  final int slotB;
  final int comboStreak;
  final int pointsAwarded;
}

final class GoldenPairAwarded extends GameEvent {
  GoldenPairAwarded();
  int get coins => 75;
  int get moves => 2;
}

final class PairMismatched extends GameEvent {
  const PairMismatched(this.slotA, this.slotB, this.cue);
  final int slotA;
  final int slotB;
  final AnimationCue cue;
}

final class FlashPeekStarted extends GameEvent {
  const FlashPeekStarted(this.cue);
  final AnimationCue cue;
  int get durationSec => cue.duration.inSeconds;
}

final class FlashPeekEnded extends GameEvent {
  const FlashPeekEnded();
}

final class BoardReconcileRequired extends GameEvent {
  const BoardReconcileRequired(this.snapshot);
  final BoardModel snapshot;
}

final class LevelWon extends GameEvent {
  const LevelWon(this.stars, this.score, this.coins);
  final int stars;
  final int score;
  final int coins;
}

final class LevelLost extends GameEvent {
  const LevelLost(this.reason);
  final LossReason reason;
}

final class BossTelegraphStarted extends GameEvent {
  const BossTelegraphStarted(this.targets, this.cue);
  final List<int> targets;
  final AnimationCue cue;
}

/// Each target moves to the next position in the ordered cycle.
final class BossSwapStarted extends GameEvent {
  const BossSwapStarted(this.targets, this.cue);
  final List<int> targets;
  final AnimationCue cue;
}

final class BossSwapExecuted extends GameEvent {
  const BossSwapExecuted(this.targets);
  final List<int> targets;
}

final class BossShieldBroken extends GameEvent {
  const BossShieldBroken();
}

final class FrostApplied extends GameEvent {
  const FrostApplied(this.slotId);
  final int slotId;
}

final class FrostCracked extends GameEvent {
  const FrostCracked(this.slotId);
  final int slotId;
}

final class CobaltCatacombsUnlocked extends GameEvent {
  const CobaltCatacombsUnlocked();
}

final class ChainsReleased extends GameEvent {
  const ChainsReleased(this.count);
  final int count;
}
