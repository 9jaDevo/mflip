import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/local/save_session.dart';
import 'engine/progression/session_progress.dart';
import 'features/gameplay/gameplay_screen.dart';
import 'game/mflip_palette.dart';
import 'services/monetization/monetization_session.dart';

final sessionProvider = Provider((ref) => SessionProgress());

/// Application root for mFlip.
///
/// Expects to be mounted under a `ProviderScope` (see `main.dart`).
/// Opens the Sunlit Crypt gameplay screen.
class MFlipApp extends ConsumerWidget {
  const MFlipApp({super.key, this.saves, this.monetization});
  final MonetizationSession? monetization;
  final SaveSession? saves;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'mFlip',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: MFlipPalette.accent,
        scaffoldBackgroundColor: MFlipPalette.letterbox,
      ),
      home: GameplayScreen(
        progress: saves?.progress ?? ref.watch(sessionProvider),
        saves: saves,
        monetization: monetization,
      ),
    );
  }
}
