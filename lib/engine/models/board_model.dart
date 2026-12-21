import 'relic_type.dart';
import 'vault_slot.dart';

/// Owns all logical slot state. Transitions return new immutable snapshots.
final class BoardModel {
  BoardModel._(this.rows, this.cols, List<VaultSlot> slots)
    : slots = List.unmodifiable(slots);

  factory BoardModel.seeded({
    required int rows,
    required int cols,
    required int seed,
    Map<int, SlotModifier> modifiers = const {},
  }) {
    validateDimensions(rows, cols);
    final count = rows * cols;
    for (final slotId in modifiers.keys) {
      RangeError.checkValueInInterval(slotId, 0, count - 1, 'slotId');
    }
    final relics = [
      for (final relic in RelicType.values.take(count ~/ 2)) ...[relic, relic],
    ];
    _shuffle(relics, seed);
    return BoardModel._(rows, cols, [
      for (var i = 0; i < count; i++)
        VaultSlot(
          slotId: i,
          relicId: relics[i],
          modifier: modifiers[i] ?? SlotModifier.none,
        ),
    ]);
  }

  final int rows;
  final int cols;
  final List<VaultSlot> slots;

  int get totalPairs => slots.length ~/ 2;
  int get pairsMatched =>
      slots.where((slot) => slot.state == SlotState.matched).length ~/ 2;
  bool get isCleared => pairsMatched == totalPairs;

  static void validateDimensions(int rows, int cols) {
    final maxSlots = RelicType.values.length * 2;
    if (rows < 1 ||
        cols < 1 ||
        rows > maxSlots ||
        cols > maxSlots ||
        rows * cols > maxSlots ||
        (rows * cols).isOdd) {
      throw ArgumentError(
        'A board needs an even number of slots from 2 to $maxSlots.',
      );
    }
  }

  bool canReveal(int slotId) =>
      slotId >= 0 &&
      slotId < slots.length &&
      slots[slotId].state == SlotState.faceDown;

  BoardModel reveal(int slotId) {
    if (!canReveal(slotId) ||
        slots.where((slot) => slot.state == SlotState.faceUpTemp).length >= 2) {
      throw StateError('Cannot reveal slot $slotId.');
    }
    return BoardModel._(rows, cols, [
      for (final slot in slots)
        if (slot.slotId == slotId)
          slot.withState(SlotState.faceUpTemp)
        else
          slot,
    ]);
  }

  BoardModel matchRevealedPair() {
    final revealed = slots.where((slot) => slot.state == SlotState.faceUpTemp);
    if (revealed.length != 2 ||
        revealed.first.relicId != revealed.last.relicId) {
      throw StateError(
        'Matching requires two revealed slots with the same relic.',
      );
    }
    return _replaceRevealed(SlotState.matched);
  }

  BoardModel hideRevealed() => _replaceRevealed(SlotState.faceDown);

  BoardModel _replaceRevealed(SlotState state) => BoardModel._(rows, cols, [
    for (final slot in slots)
      if (slot.state == SlotState.faceUpTemp) slot.withState(state) else slot,
  ]);
}

/// Stable seeded Fisher–Yates. The integer arithmetic stays exact on the web
/// and replay layouts do not depend on the SDK's Random implementation.
void _shuffle(List<RelicType> relics, int seed) {
  const modulus = 2147483647;
  const range = modulus - 1;
  var state = seed % range + 1;
  for (var i = relics.length - 1; i > 0; i--) {
    final bound = i + 1;
    final limit = range - range % bound;
    do {
      state = state * 48271 % modulus;
    } while (state - 1 >= limit);
    final j = (state - 1) % bound;
    final relic = relics[i];
    relics[i] = relics[j];
    relics[j] = relic;
  }
}
