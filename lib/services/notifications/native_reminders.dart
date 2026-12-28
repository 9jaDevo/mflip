import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../engine/progression/session_progress.dart';
import '../../engine/retention/retention_rules.dart';
import 'retention_notifications.dart';

class NativeReminders implements LocalReminderScheduler {
  static const channel = MethodChannel('mflip/reminders');
  bool keys = false, streak = false;
  bool ready = false;
  Future<void> load() async {
    try {
      final store = SharedPreferencesAsync();
      keys = await store.getBool('vault.keys') ?? false;
      streak = await store.getBool('vault.streak') ?? false;
      ready = true;
    } on Object {
      ready = false;
    }
  }

  Future<bool> change(
    SessionProgress p, {
    required bool key,
    required bool value,
  }) async {
    if (!ready || p.current < 3) return false;
    try {
      if (value && await channel.invokeMethod<bool>('request') != true) {
        return false;
      }
      await SharedPreferencesAsync().setBool(
        key ? 'vault.keys' : 'vault.streak',
        value,
      );
      if (key) {
        keys = value;
      } else {
        streak = value;
      }
      await sync(p);
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> sync(SessionProgress p) async {
    if (!ready) return;
    final now = DateTime.now();
    final since = p.keyRegenSince;
    final next = DateTime(now.year, now.month, now.day, 19);
    try {
      await scheduleRetentionReminders(
        this,
        unlockedLevel: p.current,
        consent: keys || streak,
        now: now,
        keysFullUtc: keys && since != null
            ? since.add(keyInterval * (p.keyCapacity - p.vaultKeys))
            : null,
        streakReminder: streak
            ? (now.isBefore(next)
                  ? next
                  : DateTime(now.year, now.month, now.day + 1, 19))
            : null,
      );
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> replaceRetentionReminders(List<Reminder> reminders) =>
      channel.invokeMethod<void>('replace', {
        for (final r in reminders) r.kind.name: r.at.millisecondsSinceEpoch,
      });
}
