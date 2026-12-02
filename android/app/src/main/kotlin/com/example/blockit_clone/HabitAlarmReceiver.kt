package com.example.blockit_clone

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Habit alarm: 5 min before (reminder), at start (notification; with auto-start it also brings
 * Blockit forward, even over the lock screen), and 5 min after (nudge, skipped if the habit is
 * already handled or running). Notifications always fire; only auto-start is optional.
 */
class HabitAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val h = HabitAlarms.find(context, id) ?: return // habit was deleted; ignore the stale alarm
        // Alarms armed before this field existed have no day; they are for the current window.
        val day = intent.getStringExtra("day")?.takeIf { it.isNotEmpty() } ?: HabitAlarms.currentDay(h)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (intent.action == ACTION_DONE) {
            HabitAlarms.markDone(context, id, day) // no-op once the window has closed
            for (k in intArrayOf(HabitAlarms.START, HabitAlarms.REMIND, HabitAlarms.NUDGE))
                nm.cancel(id.hashCode() * 3 + k)
            HabitAlarms.scheduleAll(context) // that window is done -> arm the next one
            Widgets.refreshAll(context)
            return
        }
        val name = intent.getStringExtra("name") ?: "Habit"
        val kind = intent.getIntExtra("kind", HabitAlarms.START)

        val end = HabitAlarms.windowEnd(h, day)
        if (kind == HabitAlarms.NUDGE && (HabitAlarms.doneOn(h, day) ||
                BlockitAccessibilityService.isGeneralBlockingEnabled || System.currentTimeMillis() >= end)) return
        if (System.currentTimeMillis() >= end) {
            // Late alarm (device was off/dozing): the window is over, so don't pop the app open.
            HabitAlarms.scheduleAll(context)
            Widgets.refreshAll(context)
            return
        }
        val autoLaunch = kind == HabitAlarms.START && HabitAlarms.autoStart(h)

        val open = Intent(context, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            .putExtra("habit_start", autoLaunch)
        val tap = PendingIntent.getActivity(context, id.hashCode() * 3 + kind, open,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        val (title, text) = when (kind) {
            HabitAlarms.REMIND -> "Almost time!" to "$name starts in 5 minutes."
            HabitAlarms.NUDGE -> "Are you there?" to "You haven't started your $name session yet!"
            else -> "Time for $name" to
                if (autoLaunch) "Your focus session is starting." else "Tap to start your focus session."
        }
        nm.createNotificationChannel(
            NotificationChannel("blockit_habits", "Habit reminders", NotificationManager.IMPORTANCE_HIGH))
        val n = Notification.Builder(context, "blockit_habits")
            .setSmallIcon(R.drawable.ic_w_timer)
            .setContentTitle(title).setContentText(text)
            .setContentIntent(tap).setAutoCancel(true)
            // Done is only valid until the window closes, so the notification goes away then.
            .setTimeoutAfter((end - System.currentTimeMillis()).coerceAtLeast(1))
            .addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(context, R.mipmap.ic_launcher), "Done",
                PendingIntent.getBroadcast(context, id.hashCode(),
                    Intent(context, HabitAlarmReceiver::class.java).setAction(ACTION_DONE).putExtra("id", id).putExtra("day", day),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)).build())
        if (autoLaunch) n.setCategory(Notification.CATEGORY_ALARM).setFullScreenIntent(tap, true)
        nm.notify(id.hashCode() * 3 + kind, n.build())

        if (autoLaunch) try { context.startActivity(open) } catch (_: Exception) {}
        if (kind == HabitAlarms.START) HabitAlarms.scheduleAll(context) // roll the alarms forward to tomorrow
        Widgets.refreshAll(context) // habit status on the widget changes with the alarm
    }

    companion object {
        const val ACTION_DONE = "com.example.blockit_clone.HABIT_DONE"
    }
}
