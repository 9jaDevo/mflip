import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../game/mflip_game.dart';
import '../../game/mflip_palette.dart';

/// Design aspect ratios the gameplay stage is letterboxed to.
enum StageAspect {
  /// Phones held upright.
  portrait(9 / 16),

  /// Landscape phones, tablets, Google Play Games on PC, future web.
  widescreen(16 / 9);

  const StageAspect(this.ratio);

  /// Width divided by height.
  final double ratio;

  /// Picks the stage for the available space: landscape (or square) space
  /// gets 16:9; portrait space gets 9:16.
  static StageAspect forSize(Size size) =>
      size.width >= size.height ? widescreen : portrait;
}

/// Hosts the Flame [MFlipGame] inside a responsive, letterboxed stage.
///
/// The stage is the largest centered 9:16 (portrait) or 16:9 (widescreen)
/// box that fits inside the safe area. The rest is filled with the letterbox
/// color. Switching orientation changes only the stage ratio: the widget
/// tree keeps its shape, so the same game instance survives and just
/// receives `onGameResize`.
class GameplayScreen extends StatelessWidget {
  const GameplayScreen({super.key});

  /// Key of the [AspectRatio] that frames the game (for tests and tooling).
  static const Key stageKey = ValueKey<String>('gameplay-stage');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MFlipPalette.letterbox,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final aspect = StageAspect.forSize(constraints.biggest);
            return Center(
              child: AspectRatio(
                key: stageKey,
                aspectRatio: aspect.ratio,
                child: const GameWidget<MFlipGame>.controlled(
                  gameFactory: MFlipGame.new,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
