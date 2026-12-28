import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/app.dart';
import 'package:mflip/features/gameplay/gameplay_screen.dart';
import 'package:mflip/game/mflip_game.dart';

/// Pumps the real app root and lets the Flame game finish loading.
///
/// `pumpAndSettle` is not used: the Flame game loop ticks every frame, so the
/// tree never "settles".
Future<void> _bootApp(WidgetTester tester) async {
  await tester.pumpWidget(const ProviderScope(child: MFlipApp()));
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void _setViewport(WidgetTester tester, Size logicalSize) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = logicalSize;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('MFlipApp renders GameplayScreen without exceptions', (
    WidgetTester tester,
  ) async {
    await _bootApp(tester);

    expect(find.byType(MFlipApp), findsOneWidget);
    expect(find.byType(GameplayScreen), findsOneWidget);
    expect(find.byType(GameWidget<MFlipGame>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('responsive stage', () {
    double stageRatio(WidgetTester tester) {
      final size = tester.getSize(find.byKey(GameplayScreen.stageKey));
      return size.width / size.height;
    }

    testWidgets('portrait viewport letterboxes to 9:16', (
      WidgetTester tester,
    ) async {
      _setViewport(tester, const Size(1080, 2340)); // 19.5:9 phone
      await _bootApp(tester);

      expect(stageRatio(tester), moreOrLessEquals(9 / 16, epsilon: 1e-6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('widescreen viewport letterboxes to 16:9', (
      WidgetTester tester,
    ) async {
      _setViewport(tester, const Size(2560, 1440)); // PC / landscape
      await _bootApp(tester);

      expect(stageRatio(tester), moreOrLessEquals(16 / 9, epsilon: 1e-6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('rotating keeps the same game widget state', (
      WidgetTester tester,
    ) async {
      _setViewport(tester, const Size(1080, 1920));
      await _bootApp(tester);
      final stateBefore = tester.state(find.byType(GameWidget<MFlipGame>));

      _setViewport(tester, const Size(1920, 1080));
      await tester.pump(const Duration(milliseconds: 16));

      expect(stageRatio(tester), moreOrLessEquals(16 / 9, epsilon: 1e-6));
      expect(
        tester.state(find.byType(GameWidget<MFlipGame>)),
        same(stateBefore),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
