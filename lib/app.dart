import 'package:flutter/material.dart';

import 'features/gameplay/gameplay_screen.dart';
import 'game/mflip_palette.dart';

/// Application root for mFlip.
///
/// Expects to be mounted under a `ProviderScope` (see `main.dart`).
/// Phase 1 boots straight into [GameplayScreen]; routing to the saga map,
/// shop, daily and leagues features arrives in later phases.
class MFlipApp extends StatelessWidget {
  const MFlipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'mFlip',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: MFlipPalette.accent,
        scaffoldBackgroundColor: MFlipPalette.letterbox,
      ),
      home: const GameplayScreen(),
    );
  }
}
