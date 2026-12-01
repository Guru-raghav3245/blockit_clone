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

    /** Notification "Done": add today to completedDays in the same JSON Flutter reads. */
    fun markDoneToday(c: Context, id: String) {
        val prefs = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val a = habits(c)
        for (i in 0 until a.length()) {
            val h = a.getJSONObject(i)
            if (h.getString("id") != id || doneToday(h)) continue
            h.getJSONArray("completedDays").put(dayKey(Calendar.getInstance()))
        }
        prefs.edit().putString("flutter.habits_list", a.toString()).commit()
    }

    fun doneToday(h: JSONObject): Boolean {
        val k = dayKey(Calendar.getInstance())
        fun has(f: String) = (0 until h.getJSONArray(f).length()).any { h.getJSONArray(f).getString(it) == k }
        return has("completedDays") || has("failedDays")
    }

    private fun archived(h: JSONObject): Boolean =
        epochDay(dayKey(Calendar.getInstance())) >= epochDay(h.getString("startDate")) + h.getInt("targetDays")

    /** Next start: today's if still ahead and untouched, otherwise tomorrow's. */
    private fun nextStart(h: JSONObject): Calendar {
        val c = Calendar.getInstance()
        c.set(Calendar.HOUR_OF_DAY, h.getInt("startHour")); c.set(Calendar.MINUTE, h.getInt("startMinute"))
        c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0)
        if (!c.after(Calendar.getInstance()) || doneToday(h)) c.add(Calendar.DAY_OF_MONTH, 1)
        return c
    }

    private fun pending(c: Context, id: String, name: String, kind: Int): PendingIntent {
        val i = Intent(c, HabitAlarmReceiver::class.java)
            .putExtra("id", id).putExtra("name", name).putExtra("kind", kind)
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
            val start = nextStart(h).timeInMillis
            val show = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            try {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(start, show), pending(c, id, name, START))
            } catch (_: SecurityException) {
                // ponytail: exact-alarm access denied; inexact start until it is granted
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, start, pending(c, id, name, START))
            }
            if (start - 5 * 60000L > now) setExact(am, start - 5 * 60000L, pending(c, id, name, REMIND))
            setExact(am, start + 5 * 60000L, pending(c, id, name, NUDGE))
        }
    }

    /** One line for the home-screen widget. */
    fun widgetLabel(c: Context): String {
        val a = habits(c)
        var best: Pair<Long, String>? = null
        var total = 0; var done = 0
        for (i in 0 until a.length()) {
            val h = a.getJSONObject(i)
            if (archived(h)) continue
            total++
            if (doneToday(h)) done++
            val s = nextStart(h)
            if (best == null || s.timeInMillis < best.first)
                best = s.timeInMillis to "${h.getString("name")} ${android.text.format.DateFormat.format("h:mm a", s)}"
        }
        return if (total == 0) "" else "Next: ${best!!.second} · $done/$total today"
    }
}
