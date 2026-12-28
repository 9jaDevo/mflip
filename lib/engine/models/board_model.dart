import 'relic_type.dart';
import 'seeded_random.dart';
import 'vault_slot.dart';

/// Owns all logical slot state. Transitions return new immutable snapshots.
final class BoardModel {
  BoardModel._(this.rows, this.cols, List<VaultSlot> slots)
    : slots = List.unmodifiable(slots);

  factory BoardModel.seeded({
    required int rows,
    required int cols,
    required int seed,
    int? activeSlots,
    Map<int, SlotModifier> modifiers = const {},
  }) {
    validateDimensions(rows, cols);
    final count = activeSlots ?? rows * cols;
    validateCount(rows, cols, count);
    for (final slotId in modifiers.keys) {
      RangeError.checkValueInInterval(slotId, 0, count - 1, 'slotId');
    }
    final relics = [
      for (final relic in RelicType.values.take(count ~/ 2)) ...[relic, relic],
    ];
    _shuffle(relics, seed);
    final gold = modifiers.keys
        .where((i) => modifiers[i] == SlotModifier.golden)
        .toList();
    if (gold.length == 2) {
      final other = Iterable<int>.generate(
        count,
      ).firstWhere((i) => i != gold.first && relics[i] == relics[gold.first]);
      relics[other] = relics[gold.last];
      relics[gold.last] = relics[gold.first];
    }
    // At most N unchained slots can have a chained mate. Requiring
    // > N free neighbours gives every chain a playable adjacent pair,
    // independent of shuffle, frost or swaps among the free slots.
    final chains = modifiers.keys
        .where((i) => modifiers[i] == SlotModifier.chained)
        .toSet();
    for (final id in chains) {
      final neighbours = Iterable<int>.generate(
        count,
      ).where((i) => !chains.contains(i) && _adjacent(id, i, cols, count));
      if (neighbours.length <= chains.length) {
        throw ArgumentError('Unsafe chain placement at $id');
      }
    }
    return BoardModel._(rows, cols, [
      for (var i = 0; i < count; i++)
        VaultSlot(
          slotId: i,
          relicId: relics[i],
          modifier: modifiers[i] ?? SlotModifier.none,
        ),
    ]);
  }

  factory BoardModel.restore(
    int rows,
    int cols,
    List<VaultSlot> slots, {
    int? activeSlots,
  }) {
    validateDimensions(rows, cols);
    validateCount(rows, cols, slots.length);
    if (slots.length != (activeSlots ?? rows * cols)) {
      throw const FormatException('Invalid slot count');
    }
    final relics = <RelicType, List<VaultSlot>>{};
    for (var id = 0; id < slots.length; id++) {
      final slot = slots[id];
      if (slot.slotId != id ||
          (slot.modifier == SlotModifier.chained &&
              slot.state != SlotState.faceDown)) {
        throw const FormatException('Invalid slot checkpoint');
      }
      (relics[slot.relicId] ??= []).add(slot);
    }
    if (relics.values.any(
      (pair) =>
          pair.length != 2 ||
          (pair.first.state == SlotState.matched) !=
              (pair.last.state == SlotState.matched),
    )) {
      throw const FormatException('Invalid relic pairs');
    }
    final free = slots
        .where(
          (slot) =>
              slot.state != SlotState.matched &&
              slot.modifier != SlotModifier.chained,
        )
        .map((slot) => slot.slotId)
        .toSet();
    final chained = slots
        .where((slot) => slot.modifier == SlotModifier.chained)
        .toList();
    // Validate that the remaining dependency graph can be unlocked.
    var changed = true;
    while (changed) {
      changed = false;
      for (final slot in chained) {
        if (free.contains(slot.slotId)) continue;
        if (free.any(
          (id) =>
              _adjacent(id, slot.slotId, cols, slots.length) &&
              relics[slots[id].relicId]!.every(
                (mate) =>
                    free.contains(mate.slotId) ||
                    mate.state == SlotState.faceUpTemp,
              ),
        )) {
          free.add(slot.slotId);
          changed = true;
        }
      }
    }
    if (chained.any((slot) => !free.contains(slot.slotId))) {
      throw const FormatException('Deadlocked chains');
    }
    return BoardModel._(rows, cols, slots);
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

  static void validateCount(int rows, int cols, int count) {
    if (count.isOdd ||
        count < 2 ||
        count > rows * cols ||
        count <= (rows - 1) * cols ||
        (rows * cols - count).isOdd) {
      throw ArgumentError('Invalid active layout');
    }
  }

  static int _column(int id, int width, int count) =>
      id % width +
      (id >= count - count % width ? (width - count % width) ~/ 2 : 0);
  int column(int id) => _column(id, cols, slots.length);
  static bool _adjacent(int a, int b, int width, int count) =>
      (_column(a, width, count) - _column(b, width, count)).abs() +
          (a ~/ width - b ~/ width).abs() ==
      1;

  bool canReveal(int slotId) =>
      slotId >= 0 &&
      slotId < slots.length &&
      slots[slotId].state == SlotState.faceDown &&
      slots[slotId].modifier != SlotModifier.chained;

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
    var board = _replaceRevealed(SlotState.matched);
    for (final slot in slots) {
      if (slot.modifier == SlotModifier.chained &&
          revealed.any(
            (s) => _adjacent(slot.slotId, s.slotId, cols, slots.length),
          )) {
        board = board.changeFaceDownModifier(slot.slotId, SlotModifier.none);
      }
    }
    return board;
  }

  /// Cycles payloads in order. Validate the whole permutation before publishing.
  BoardModel rotateFaceDown(List<int> ids) {
    if (ids.length < 2 ||
        ids.toSet().length != ids.length ||
        !ids.every(canReveal)) {
      throw ArgumentError.value(
        ids,
        'ids',
        'Expected distinct face-down slots',
      );
    }
    final next = List<VaultSlot>.of(slots);
    for (var i = 0; i < ids.length; i++) {
      final source = slots[ids[i]];
      final destination = ids[(i + 1) % ids.length];
      next[destination] = VaultSlot(
        slotId: destination,
        relicId: source.relicId,
        modifier: source.modifier,
      );
    }
    return BoardModel._(rows, cols, next);
  }

  BoardModel changeFaceDownModifier(int id, SlotModifier modifier) {
    if (slots[id].state != SlotState.faceDown) {
      throw StateError('Slot $id is not face-down.');
    }
    final next = List<VaultSlot>.of(slots);
    next[id] = VaultSlot(
      slotId: id,
      relicId: slots[id].relicId,
      modifier: modifier,
    );
    return BoardModel._(rows, cols, next);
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
  final random = SeededRandom(seed);
  for (var i = relics.length - 1; i > 0; i--) {
    final j = random.nextInt(i + 1);
    final relic = relics[i];
    relics[i] = relics[j];
    relics[j] = relic;
  }
}
