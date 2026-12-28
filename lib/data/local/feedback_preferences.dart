import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores feedback preferences only. Progression is scoped to the game screen.
final class FeedbackPreferences {
  SharedPreferencesAsync? _storage;
  static const _mute = 'mflip.soundMuted';
  static const _haptics = 'mflip.hapticsEnabled';

  SharedPreferencesAsync? get _availableStorage {
    try {
      return _storage ??= SharedPreferencesAsync();
    } on StateError {
      // A headless embedder may have no preferences plugin registered.
      return null;
    }
  }

  Future<({bool muted, bool haptics})> load() async {
    try {
      final storage = _availableStorage;
      return (
        muted: await storage?.getBool(_mute) ?? false,
        haptics: await storage?.getBool(_haptics) ?? true,
      );
    } on PlatformException {
      return (muted: false, haptics: true);
    } on MissingPluginException {
      return (muted: false, haptics: true);
    }
  }

  Future<void> setMuted(bool value) => _save(_mute, value);
  Future<void> setHaptics(bool value) => _save(_haptics, value);

  Future<void> _save(String key, bool value) async {
    try {
      await _availableStorage?.setBool(key, value);
    } on PlatformException {
      // The setting remains available for the active session.
    } on MissingPluginException {
      // The setting remains available for the active session.
    }
  }
}
