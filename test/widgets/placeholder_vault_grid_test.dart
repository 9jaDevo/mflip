import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/game/mflip_game.dart';

void main() {
  // Keep the Phase 1 geometry regression against the playable board.
  for (final stage in const <String, Size>{
    'portrait 9:16': Size(270, 480),
    'widescreen 16:9': Size(480, 270),
  }.entries) {
    testWidgets('${stage.key}: centered playable 3x2 grid fits the stage', (
      tester,
    ) async {
      final game = MFlipGame();
      rootBundle.clear();
      await tester.runAsync(() async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: stage.value.width,
                height: stage.value.height,
                child: GameWidget<MFlipGame>(game: game),
              ),
            ),
          ),
        );
      });
      for (var attempt = 0; attempt < 35 && !game.isReady; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.isReady, isTrue);
      game.startRun(
        LevelConfig(
          levelId: 1,
          chapter: 1,
          rows: 2,
          cols: 3,
          moves: 10,
          timerSec: 45,
        ),
        assist: false,
        seed: 41,
      );
      await tester.pump(const Duration(milliseconds: 16));
      game.update(.016);
      await tester.pump(const Duration(milliseconds: 16));
      final slots = game.vaults;
      expect(slots, hasLength(6));
      expect(slots.every((slot) => slot.isMounted), isTrue);
      expect(slots.map((slot) => slot.position.x).toSet(), hasLength(3));
      expect(slots.map((slot) => slot.position.y).toSet(), hasLength(2));
      final left = slots.map((slot) => slot.position.x).reduce(math.min);
      final right = slots
          .map((slot) => slot.position.x + slot.size.x)
          .reduce(math.max);
      final top = slots.map((slot) => slot.position.y).reduce(math.min);
      final bottom = slots
          .map((slot) => slot.position.y + slot.size.y)
          .reduce(math.max);
      expect(left + right, closeTo(0, .001));
      expect(top + bottom, closeTo(0, .001));
      expect(right - left, lessThan(stage.value.width));
      expect(bottom - top, lessThan(stage.value.height));
      expect(tester.takeException(), isNull);
    });
  }
}
