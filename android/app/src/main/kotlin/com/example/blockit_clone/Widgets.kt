package com.example.blockit_clone

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.accessibility.AccessibilityManager
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import java.util.Calendar

/** Shared helpers for the Focus, Reels and Habits home-screen widgets. */
object Widgets {
    const val PEACH = 0xFFEED2C2.toInt()
    const val DARK = 0xFF151211.toInt()
    const val DARK_MUTED = 0x99151211.toInt()
    const val WHITE = 0xFFFFFFFF.toInt()
    const val MUTED = 0xFF8A8380.toInt()
    const val GREEN = 0xFF4CAF50.toInt()
    const val RED = 0xFFFF6E6E.toInt()

    fun data(c: Context) = HomeWidgetPlugin.getData(c)

    /** Re-render every placed widget of every kind (cheap no-op for kinds that aren't placed). */
    fun refreshAll(c: Context) {
        val mgr = AppWidgetManager.getInstance(c)
        fun ids(cls: Class<*>) = mgr.getAppWidgetIds(ComponentName(c, cls))
        ids(TimerWidgetProvider::class.java).forEach { TimerWidgetProvider.render(c, mgr, it) }
        ids(ReelsWidgetProvider::class.java).forEach { ReelsWidgetProvider.render(c, mgr, it) }
        ids(HabitsWidgetProvider::class.java).forEach { HabitsWidgetProvider.render(c, mgr, it) }
    }

    /** (width, height) in dp. In portrait the launcher reports width as MIN_WIDTH and height as MAX_HEIGHT. */
    fun sizeDp(mgr: AppWidgetManager, id: Int): Pair<Int, Int> {
        val o = mgr.getAppWidgetOptions(id)
        return o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) to
            o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
    }

    fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
        c, 0,
        Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    fun broadcast(c: Context, cls: Class<*>, action: String, code: Int, extra: String? = null): PendingIntent =
        PendingIntent.getBroadcast(
            c, code,
            Intent(c, cls).setAction(action).apply { if (extra != null) putExtra("id", extra) },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    fun accessibilityEnabled(c: Context): Boolean {
        val am = c.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).any {
            it.resolveInfo.serviceInfo.packageName == c.packageName &&
                it.resolveInfo.serviceInfo.name == BlockitAccessibilityService::class.java.name
        }
    }

    /** Minutes from today's completed (non-ejected) sessions, read from Flutter's sessions_list. */
    fun focusMinutesToday(c: Context): Int {
        val raw = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.sessions_list", null) ?: return 0
        val today = HabitAlarms.dayKey(Calendar.getInstance())
        return try {
            val a = JSONArray(raw)
            (0 until a.length()).map { a.getJSONObject(it) }
                .filter { it.optString("startTime").startsWith(today) && !it.optBoolean("usedParachute") }
                .sumOf { it.optInt("durationMinutes") }
        } catch (_: Exception) {
            0
        }
    }

    /** Reels-free minutes today: synced records (ISO timestamps) plus the not-yet-synced native buffer (ms). */
    fun reelsFreeMinutesToday(c: Context): Int {
        val prefs = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val today = HabitAlarms.dayKey(Calendar.getInstance())
        fun arr(key: String) = try {
            JSONArray(prefs.getString(key, "[]") ?: "[]").let { a -> (0 until a.length()).map { a.getJSONObject(it) } }
        } catch (_: Exception) {
            emptyList()
        }
        val synced = arr("flutter.reels_free_time_list")
            .filter { it.optString("timestamp").startsWith(today) }.sumOf { it.optInt("durationMinutes") }
        val pending = arr("flutter.native_reels_free_time_buffer").filter {
            HabitAlarms.dayKey(Calendar.getInstance().apply { timeInMillis = it.optLong("timestamp") }) == today
        }.sumOf { it.optInt("durationMinutes") }
        return synced + pending
    }

    fun formatMinutes(m: Int) = when {
        m < 60 -> "${m}m"
        m % 60 == 0 -> "${m / 60}h"
        else -> "${m / 60}h ${m % 60}m"
    }
}

/**
 * Single source of truth for the Reels blocker switch, persisted so it survives process death
 * (it used to live only in a static field, so the app, the widget and the service could disagree).
 */
object ReelsBlock {
    private const val KEY = "widget_reels_blocking_enabled"

    fun isOn(c: Context) = Widgets.data(c).getBoolean(KEY, false)

    fun set(c: Context, on: Boolean) {
        Widgets.data(c).edit().putBoolean(KEY, on).apply()
        BlockitAccessibilityService.isReelsBlockingEnabled = on
        Widgets.refreshAll(c)
    }
}
