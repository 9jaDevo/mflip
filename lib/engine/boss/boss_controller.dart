import '../models/board_model.dart';
import '../models/seeded_random.dart';
import '../models/vault_slot.dart';
import 'boss_definition.dart';

/// A true result consumes the opportunity to swap on this resolved move.
/// A future booster can own its charge count and supply this callback.
typedef BossSwapGuard = bool Function();

final class BossController {
  BossController(
    this.definition, {
    this.intervalOverride,
    required int seed,
    BossSwapGuard? blockSwap,
  }) : _random = SeededRandom(seed + 104729),
       _blockSwap = blockSwap;
  final BossDefinition definition;
  final int? intervalOverride;
  int get interval => intervalOverride ?? definition.interval;
  BossController.restore(
    this.definition,
    int randomState,
    this._movesUntilSwap,
    this._blockSwap, [
    this.intervalOverride,
  ]) : _random = SeededRandom.restore(randomState) {
    if (_movesUntilSwap < 1 || _movesUntilSwap > interval) {
      throw const FormatException('Invalid boss cooldown');
    }
  }

  int get randomState => _random.state;
  final SeededRandom _random;
  final BossSwapGuard? _blockSwap;
  int _movesUntilSwap = 0;

  int get movesUntilSwap => _movesUntilSwap == 0 ? interval : _movesUntilSwap;

  List<int> afterMove(BoardModel board, {required bool canAct}) {
    _movesUntilSwap = movesUntilSwap - 1;
    if (_movesUntilSwap != 0 || !canAct) return const [];
    final pool = [
      for (final slot in board.slots)
        if (board.canReveal(slot.slotId)) slot.slotId,
    ];
    if (pool.length < definition.minTargets || (_blockSwap?.call() ?? false)) {
      return const [];
    }
    final max = pool.length.clamp(definition.minTargets, definition.maxTargets);
    final count =
        definition.minTargets +
        _random.nextInt(max - definition.minTargets + 1);
    return List.unmodifiable([
      for (var i = 0; i < count; i++)
        pool.removeAt(_random.nextInt(pool.length)),
    ]);
  }

  int? frostTarget(BoardModel board) {
    if (!definition.frostOnMismatch) return null;
    final pool = [
      for (final slot in board.slots)
        if (slot.state == SlotState.faceDown &&
            slot.modifier == SlotModifier.none)
          slot.slotId,
    ];
    return pool.isEmpty ? null : pool[_random.nextInt(pool.length)];
  }
}
