import 'dart:ui';

import 'package:flame/game.dart';

import 'components/placeholder_vault_grid.dart';
import 'mflip_palette.dart';

/// Root Flame game for mFlip: the Presentation & Juice layer.
///
/// Responsibilities (current and future):
///   - Render the board and animate state changes ("juice").
///   - Translate player input into intents for the Pure Dart engine.
///
/// It must never own game rules. Matching, scoring and the FSM belong to
/// `lib/engine/` and are consumed here, never re-implemented.
///
/// Phase 1 only shows a centered 3x2 [PlaceholderVaultGrid]. The default
/// camera centers world origin (0, 0) in the viewport, so components anchored
/// at the origin are centered on screen at any stage aspect ratio.
class MFlipGame extends FlameGame {
  MFlipGame();

  @override
  Color backgroundColor() => MFlipPalette.stage;

  @override
  Future<void> onLoad() async {
    await world.add(PlaceholderVaultGrid());
  }
}
