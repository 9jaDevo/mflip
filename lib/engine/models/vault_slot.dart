import 'relic_type.dart';

enum SlotState { faceDown, faceUpTemp, matched }

enum SlotModifier { none, chained, frost, golden, wildcard }

/// An immutable slot snapshot. Its position and relic identity are independent.
final class VaultSlot {
  const VaultSlot({
    required this.slotId,
    required this.relicId,
    this.state = SlotState.faceDown,
    this.modifier = SlotModifier.none,
  });

  final int slotId;
  final RelicType relicId;
  final SlotState state;
  final SlotModifier modifier;

  VaultSlot withState(SlotState state) => VaultSlot(
    slotId: slotId,
    relicId: relicId,
    state: state,
    modifier: modifier,
  );
}
