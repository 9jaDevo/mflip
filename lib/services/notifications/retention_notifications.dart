import '../../engine/retention/retention_rules.dart';

enum RetentionReminder { keysFull, dailyStreak }

typedef Reminder = ({RetentionReminder kind, DateTime at});

/// Implementations replace this feature's pending reminders using stable IDs.
abstract interface class LocalReminderScheduler {
  Future<void> replaceRetentionReminders(List<Reminder> reminders);
}

Future<void> scheduleRetentionReminders(
  LocalReminderScheduler scheduler, {
  required int unlockedLevel,
  required bool consent,
  required DateTime now,
  DateTime? keysFullUtc,
  DateTime? streakReminder,
}) async {
  if (!notificationEligible(unlockedLevel, consent)) {
    await scheduler.replaceRetentionReminders(const []);
    return;
  }
  final local = now.toLocal();
  DateTime? permitted(DateTime? candidate) {
    if (candidate == null) return null;
    final time = candidate.toLocal();
    if (!time.isAfter(local)) return null;
    if (time.hour >= 22) {
      return DateTime(time.year, time.month, time.day + 1, 8);
    }
    if (time.hour < 8) return DateTime(time.year, time.month, time.day, 8);
    return time;
  }

  await scheduler.replaceRetentionReminders([
    if (permitted(keysFullUtc) case final at?)
      (kind: RetentionReminder.keysFull, at: at),
    if (permitted(streakReminder) case final at?)
      (kind: RetentionReminder.dailyStreak, at: at),
  ]);
}
