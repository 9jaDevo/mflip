// Called inside the owning campaign or verified Daily transaction.
export function legacyRef(db, uid) {
  return db.collection('phase5Progress').doc(uid).collection('legacy').doc('activity');
}

export function advanceActivity(previous = {}, now, daily = false) {
  const day = Math.floor(now / 86400000);
  const stats = {...previous};
  if (day > (stats.day ?? -1)) {
    stats.streak = stats.day === day - 1 ? Math.min(365, stats.streak + 1) : 1;
    stats.day = day;
    stats.days = Math.max(stats.days ?? 0, stats.streak);
    for (const n of [14,30,90,365]) {
      if (stats.streak === n) stats['days'+n] ??= day;
    }
  }
  if (daily && day > (stats.dailyDay ?? -1)) {
    stats.dailyDay = day;
    stats.daily = Math.min(365, (stats.daily ?? 0) + 1);
    for (const n of [30,100,200,365]) {
      if (stats.daily === n) stats['daily'+n] ??= day;
    }
  }
  return stats;
}

export function publicStats(stats = {}) {
  const {day, streak, dailyDay, ...summary} = stats;
  return summary;
}
