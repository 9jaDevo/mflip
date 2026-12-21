import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/game/components/placeholder_vault_grid.dart';
import 'package:mflip/game/components/vault_placeholder.dart';
import 'package:mflip/game/mflip_game.dart';

/// Mounts [MFlipGame] in a fixed-size box and returns its placeholder grid.
Future<PlaceholderVaultGrid> _mountGrid(
  WidgetTester tester,
  MFlipGame game,
  Size stage,
) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: stage.width,
          height: stage.height,
          child: GameWidget<MFlipGame>(game: game),
        ),
      ),
    ),
  );
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  return game.world.children.whereType<PlaceholderVaultGrid>().single;
}

void main() {
  // Flame stores vectors as float32, so bounds are compared with a tolerance.
  const epsilon = 1e-3;

  // Both stages fit inside the default 800x600 test surface unclamped.
  for (final stage in const <String, Size>{
    'portrait 9:16': Size(270, 480),
    'widescreen 16:9': Size(480, 270),
  }.entries) {
    testWidgets('${stage.key}: centered 3x2 grid fits the stage', (
      WidgetTester tester,
    ) async {
      final game = MFlipGame();
      final grid = await _mountGrid(tester, game, stage.value);
      final slots = grid.children.whereType<VaultPlaceholder>().toList();

      expect(game.size, Vector2(stage.value.width, stage.value.height));

      // 3 columns x 2 rows of mounted slots.
      expect(slots, hasLength(6));
      expect(
        slots.map((VaultPlaceholder s) => s.position.x).toSet(),
        hasLength(3),
      );
      expect(
        slots.map((VaultPlaceholder s) => s.position.y).toSet(),
        hasLength(2),
      );

      // Centered on world origin, which the default camera maps to the
      // viewport center.
      expect(grid.anchor, Anchor.center);
      expect(grid.position, Vector2.zero());

      // Non-empty, and fully inside the stage.
      expect(grid.size.x, greaterThan(0));
      expect(grid.size.y, greaterThan(0));
      expect(grid.size.x, lessThanOrEqualTo(game.size.x));
      expect(grid.size.y, lessThanOrEqualTo(game.size.y));

      // Every slot lies within the grid bounds.
      for (final slot in slots) {
        expect(slot.faceSize, greaterThan(0));
        expect(
          slot.position.x + slot.size.x,
          lessThanOrEqualTo(grid.size.x + epsilon),
        );
        expect(
          slot.position.y + slot.size.y,
          lessThanOrEqualTo(grid.size.y + epsilon),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
