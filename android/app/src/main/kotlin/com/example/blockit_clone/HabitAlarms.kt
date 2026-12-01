package com.example.blockit_clone

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

/**
 * Arms the habit alarms from the habits JSON that Flutter saves in SharedPreferences
 * (key flutter.habits_list). Reading the same data natively lets alarms re-arm themselves
 * after each firing and after a reboot without the app being open.
 */
object HabitAlarms {
    const val START = 0
    const val REMIND = 1
    const val NUDGE = 2

    private fun habits(c: Context) = org.json.JSONArray(
        c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.habits_list", "[]") ?: "[]")

    fun dayKey(cal: Calendar) =
        String.format("%04d-%02d-%02d", cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH))

    private fun epochDay(key: String): Long {
        val p = key.split("-").map { it.toInt() }
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        cal.clear(); cal.set(p[0], p[1] - 1, p[2])
        return cal.timeInMillis / 86400000L
    }

    fun find(c: Context, id: String): JSONObject? {
        val a = habits(c)
        for (i in 0 until a.length()) if (a.getJSONObject(i).getString("id") == id) return a.getJSONObject(i)
        return null
    }

    /** Older saves only have reminderEnabled, which also gated auto-start. */
    fun autoStart(h: JSONObject) = h.optBoolean("autoStart", h.optBoolean("reminderEnabled", true))

    /** The window's start on the given day (yyyy-MM-dd). */
    private fun windowStart(h: JSONObject, day: String): Calendar {
        val p = day.split("-").map { it.toInt() }
        return Calendar.getInstance().apply {
            clear(); set(p[0], p[1] - 1, p[2], h.getInt("startHour"), h.getInt("startMinute"))
        }
    }

    /** When the window that started on [day] closes; may be after midnight. */
    fun windowEnd(h: JSONObject, day: String): Long =
        windowStart(h, day).timeInMillis + h.getInt("durationMinutes") * 60000L

    /**
     * Day of the window open now or last opened: a window running past midnight (11:50 PM
     * for 30 min) still belongs to the day it started until it closes. Same rule as Habit.dayOf.
     */
    fun currentDay(h: JSONObject): String {
        val y = Calendar.getInstance().apply { add(Calendar.DAY_OF_MONTH, -1) }
        return if (System.currentTimeMillis() < windowEnd(h, dayKey(y))) dayKey(y) else dayKey(Calendar.getInstance())
    }

    /**
     * Notification/widget "Done" for the window that started on [day], written to the same
     * JSON Flutter reads. Allowed before or during the window (the task may be done early),
     * never after it closes.
     */
    fun markDone(c: Context, id: String, day: String): Boolean {
        val prefs = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val a = habits(c)
        for (i in 0 until a.length()) {
            val h = a.getJSONObject(i)
            if (h.getString("id") != id || doneOn(h, day)) continue
            if (System.currentTimeMillis() >= windowEnd(h, day)) return false
            h.getJSONArray("completedDays").put(day)
            prefs.edit().putString("flutter.habits_list", a.toString()).commit()
            return true
        }
        return false
    }

    /** Completed or given up on [day]. */
    fun doneOn(h: JSONObject, day: String): Boolean {
        fun has(f: String) = h.optJSONArray(f)?.let { a -> (0 until a.length()).any { a.getString(it) == day } } == true
        return has("completedDays") || has("failedDays")
    }

    private fun archived(h: JSONObject): Boolean =
        epochDay(dayKey(Calendar.getInstance())) >= epochDay(h.getString("startDate")) + h.getInt("targetDays")

    /** Next start: today's if still ahead and untouched, otherwise tomorrow's. */
    private fun nextStart(h: JSONObject): Calendar {
        val c = Calendar.getInstance()
        c.set(Calendar.HOUR_OF_DAY, h.getInt("startHour")); c.set(Calendar.MINUTE, h.getInt("startMinute"))
        c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0)
        if (!c.after(Calendar.getInstance()) || doneOn(h, dayKey(c))) c.add(Calendar.DAY_OF_MONTH, 1)
        return c
    }

    // day = the day this alarm's window starts, so a reminder at 11:57 PM for a 12:02 AM habit
    // (or a nudge after midnight) refers to the right window.
    private fun pending(c: Context, id: String, name: String, kind: Int, day: String = ""): PendingIntent {
        val i = Intent(c, HabitAlarmReceiver::class.java)
            .putExtra("id", id).putExtra("name", name).putExtra("kind", kind).putExtra("day", day)
        return PendingIntent.getBroadcast(c, id.hashCode() * 3 + kind, i,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun cancel(c: Context, id: String) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (k in intArrayOf(START, REMIND, NUDGE)) am.cancel(pending(c, id, "", k))
    }

    private fun setExact(am: AlarmManager, at: Long, pi: PendingIntent) {
        try {
            if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) throw SecurityException()
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        } catch (_: SecurityException) {
            // ponytail: inexact (may be minutes late) until the user grants exact-alarm access
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    fun scheduleAll(c: Context) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val a = habits(c)
        val now = System.currentTimeMillis()
        for (i in 0 until a.length()) {
            val h = a.getJSONObject(i)
            val id = h.getString("id"); val name = h.getString("name")
            cancel(c, id)
            if (archived(h)) continue
            val next = nextStart(h)
            val start = next.timeInMillis
            val day = dayKey(next)
            val show = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            try {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(start, show), pending(c, id, name, START, day))
            } catch (_: SecurityException) {
                // ponytail: exact-alarm access denied; inexact start until it is granted
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, start, pending(c, id, name, START, day))
            }
            if (start - 5 * 60000L > now) setExact(am, start - 5 * 60000L, pending(c, id, name, REMIND, day))
            setExact(am, start + 5 * 60000L, pending(c, id, name, NUDGE, day))
        }
    }

    /** Habits whose challenge is still running (shown on the Habits widget). */
    fun activeHabits(c: Context): List<JSONObject> {
        val a = habits(c)
        return (0 until a.length()).map { a.getJSONObject(it) }.filter { !archived(it) }
    }
}
