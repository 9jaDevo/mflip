package com.mflip.game

import android.app.*
import android.content.*
import android.os.Build
import java.util.Calendar

class VaultReminder : BroadcastReceiver() {
    companion object {
        private const val channel = "vault_reminders"
        private val kinds = listOf("keysFull", "dailyStreak")
        fun allowed(context: Context) =
            context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

        fun replace(context: Context, entries: Map<*, *>) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val prefs = context.getSharedPreferences(channel, Context.MODE_PRIVATE)
            kinds.forEachIndexed { index, kind ->
                val intent = Intent(context, VaultReminder::class.java).setAction(kind)
                val alarm = PendingIntent.getBroadcast(context, index, intent, PendingIntent.FLAG_IMMUTABLE)
                alarms.cancel(alarm)
                val at = (entries[kind] as? Number)?.toLong() ?: 0L
                prefs.edit().putLong(kind, at).apply()
                if (at > System.currentTimeMillis() && allowed(context)) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
                }
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.action ?: return
        if (kind !in kinds || !allowed(context)) return
        val prefs = context.getSharedPreferences(channel, Context.MODE_PRIVATE)
        val due = prefs.getLong(kind, 0)
        val now = Calendar.getInstance()
        // Inexact alarms can be deferred by Doze. Recheck local time at delivery.
        if (due == 0L || now.timeInMillis < due || now[Calendar.HOUR_OF_DAY] !in 8..21) return
        val today = now[Calendar.YEAR] * 1000 + now[Calendar.DAY_OF_YEAR]
        if (prefs.getInt("last_" + kind, 0) >= today) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, "Vault reminders", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_IMMUTABLE)
        val keys = kind == "keysFull"
        val message = builder.setContentTitle(if (keys) "Vault Keys Full!" else "Keep your 7-Day Streak!")
            .setContentText(if (keys) "Your keys are ready for the crypt." else "Visit the daily vault for your login reward.")
            .setContentIntent(open).setAutoCancel(true).setSmallIcon(android.R.drawable.ic_lock_idle_lock).build()
        prefs.edit().putInt("last_" + kind, today).remove(kind).apply()
        try {
            manager.notify(710 + kinds.indexOf(kind), message)
        } catch (_: SecurityException) {
            // Permission was revoked during delivery.
        }
    }
}
