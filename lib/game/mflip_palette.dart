import 'dart:ui';

/// Shared placeholder palette for the presentation layer and the Flutter
/// shell. Final art direction replaces these values in a later phase.
abstract final class MFlipPalette {
  /// Stage fill behind the board (inside the Flame canvas).
  static const Color stage = Color(0xFF14102A);

  /// Letterbox fill outside the 9:16 / 16:9 stage (Flutter side).
  static const Color letterbox = Color(0xFF07060F);

  /// Brand accent (vault trim); also seeds the Flutter theme.
  static const Color accent = Color(0xFFE5B84B);

  /// Vault face gradient, top to bottom.
  static const Color vaultFaceTop = Color(0xFF3D3180);
  static const Color vaultFaceBottom = Color(0xFF241C57);

  /// Vault 2.5D depth band (dark brass, so it reads against [stage]).
  static const Color vaultSide = Color(0xFF6E5118);
}
