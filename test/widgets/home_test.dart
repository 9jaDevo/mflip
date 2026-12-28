import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/home/home_screen.dart';

void main() {
  testWidgets('Home routes and live state fit mobile and desktop', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final progress = SessionProgress();
    int tab = -1, page = -1, play = 0;
    for (final size in [
      const Size(320, 640),
      const Size(800, 360),
      const Size(1440, 900),
    ]) {
      tester.view.physicalSize = size;
      final resume = size.width > 400;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VaultNavigation(
              index: 0,
              select: (v) => tab = v,
              child: VaultHome(
                progress: progress,
                level: 2147483647,
                resume: resume,
                status: const SizedBox(height: 95),
                play: () => play++,
                settings: () {},
                shop: () {},
                invite: () {},
                events: (v) => page = v,
                daily: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${progress.coins}'), findsOneWidget);
      expect(find.text('Level 2147483647'), findsOneWidget);
      final button = find.text(resume ? 'Resume Game' : 'Continue Playing');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.tap(find.text('Saga Map'));
      expect(tab, 1);
      await tester.ensureVisible(find.text('Leagues'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leagues'));
      expect(page, 3);
      expect(tester.takeException(), isNull);
    }
    expect(play, 3);
  });
}
