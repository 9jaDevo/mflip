import 'dart:math' as math;

import 'package:flame/components.dart';

import 'vault_placeholder.dart';

/// Phase 1 placeholder board: a centered grid of inert vault slots.
///
/// Purely visual. It holds no game state and no matching rules; the real
/// board is driven by the Pure Dart engine in a later phase.
///
/// The grid is anchored at its center and sits at world origin, which the
/// default Flame camera maps to the center of the viewport. It re-fits itself
/// whenever the game canvas is resized, so it stays centered and fully
/// visible on both the 9:16 portrait and the 16:9 widescreen stage.
class PlaceholderVaultGrid extends PositionComponent {
  PlaceholderVaultGrid({this.columns = defaultColumns, this.rows = defaultRows})
    : assert(columns > 0 && rows > 0, 'Grid needs at least one cell.'),
      super(anchor: Anchor.center, position: Vector2.zero()) {
    for (var i = 0; i < columns * rows; i++) {
      final slot = VaultPlaceholder();
      _slots.add(slot);
      add(slot);
    }
  }

  static const int defaultColumns = 3;
  static const int defaultRows = 2;

  final int columns;
  final int rows;

  final List<VaultPlaceholder> _slots = <VaultPlaceholder>[];

  /// Fraction of the stage's shorter side kept free around the grid.
  static const double stagePaddingFraction = 0.08;

  /// Gap between slots, as a fraction of the slot face size.
  static const double gapFraction = 0.14;

  /// Read-only view of the slot components, row-major order.
  List<VaultPlaceholder> get slots =>
      List<VaultPlaceholder>.unmodifiable(_slots);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _layout(size);
  }

  void _layout(Vector2 stage) {
    final padding = math.min(stage.x, stage.y) * stagePaddingFraction;
    final availableWidth = math.max(0.0, stage.x - padding * 2);
    final availableHeight = math.max(0.0, stage.y - padding * 2);

    // Each slot is a square face plus a 2.5D depth band below it.
    const depthFraction = VaultPlaceholder.depthFraction;
    final faceByWidth =
        availableWidth / (columns + (columns - 1) * gapFraction);
    final faceByHeight =
        availableHeight /
        (rows * (1 + depthFraction) + (rows - 1) * gapFraction);
    final face = math.min(faceByWidth, faceByHeight);
    final gap = face * gapFraction;
    final slotHeight = face * (1 + depthFraction);

    size.setValues(
      columns * face + (columns - 1) * gap,
      rows * slotHeight + (rows - 1) * gap,
    );

    for (var i = 0; i < _slots.length; i++) {
      final column = i % columns;
      final row = i ~/ columns;
      _slots[i]
        ..position.setValues(column * (face + gap), row * (slotHeight + gap))
        ..faceSize = face;
    }
  }
}
