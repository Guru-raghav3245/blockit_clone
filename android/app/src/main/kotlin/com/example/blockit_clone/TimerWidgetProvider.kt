package com.example.blockit_clone

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.DateFormat
import java.util.Date

/**
 * "Focus" widget (class name kept so widgets already on home screens keep working).
 * 1 row: -/duration/+ and a play button. 2+ rows: adds today's focus total and a full Start button.
 * While a session runs (Flutter writes session_start_ms/session_end_ms) it shows a live countdown.
 */
class TimerWidgetProvider : HomeWidgetProvider() {

    companion object {
        const val ACTION_INCREMENT = "com.example.blockit_clone.ACTION_INCREMENT"
        const val ACTION_DECREMENT = "com.example.blockit_clone.ACTION_DECREMENT"

        fun render(c: Context, mgr: AppWidgetManager, id: Int) {
            val (_, h) = Widgets.sizeDp(mgr, id)
            val small = h in 1..99
            val v = RemoteViews(c.packageName, if (small) R.layout.widget_focus_small else R.layout.widget_focus)
            val d = Widgets.data(c)
            val now = System.currentTimeMillis()
            val start = d.getString("session_start_ms", null)?.toLongOrNull() ?: 0L
            val end = d.getString("session_end_ms", null)?.toLongOrNull() ?: 0L
            val inSession = start > 0 && (end == 0L || end > now) // end passed = stale, show idle

            v.setViewVisibility(R.id.focus_idle, if (inSession) View.GONE else View.VISIBLE)
            v.setViewVisibility(R.id.focus_session, if (inSession) View.VISIBLE else View.GONE)

            if (inSession) {
                if (end > 0) {
                    v.setChronometer(R.id.focus_chrono, SystemClock.elapsedRealtime() + (end - now), null, true)
                    v.setChronometerCountDown(R.id.focus_chrono, true)
                    val at = DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(end))
                    v.setTextViewText(R.id.focus_session_note, if (small) "left" else "Ends at $at")
                } else {
                    v.setChronometer(R.id.focus_chrono, SystemClock.elapsedRealtime() - (now - start), null, true)
                    v.setChronometerCountDown(R.id.focus_chrono, false)
                    v.setTextViewText(R.id.focus_session_note, if (small) "open" else "Open-ended session")
                }
                v.setOnClickPendingIntent(R.id.widget_root, Widgets.openApp(c))
            } else {
                val m = d.getInt("widget_selected_duration", 15)
                val (num, unit) = when {
                    m < 60 -> "$m" to "min"
                    m % 60 == 0 -> "${m / 60}" to "hr"
                    else -> "${m / 60}:${"%02d".format(m % 60)}" to "hr"
                }
                v.setTextViewText(R.id.txt_widget_duration, num)
                v.setTextViewText(R.id.txt_widget_unit, unit)
                v.setTextViewTextSize(R.id.txt_widget_duration, android.util.TypedValue.COMPLEX_UNIT_SP,
                    if (num.contains(':')) 26f else 40f) // H:MM is wider than the 2x2 slot at 40sp
                if (!small) {
                    val today = Widgets.focusMinutesToday(c)
                    v.setTextViewText(R.id.focus_today, if (today > 0) "${Widgets.formatMinutes(today)} today" else "")
                }
                val cls = TimerWidgetProvider::class.java
                v.setOnClickPendingIntent(R.id.btn_widget_minus, Widgets.broadcast(c, cls, ACTION_DECREMENT, 0))
                v.setOnClickPendingIntent(R.id.btn_widget_plus, Widgets.broadcast(c, cls, ACTION_INCREMENT, 1))
                v.setOnClickPendingIntent(R.id.btn_widget_play, HomeWidgetLaunchIntent.getActivity(
                    c, MainActivity::class.java, Uri.parse("blockit://start?duration=$m")))
                v.setOnClickPendingIntent(R.id.widget_root, Widgets.openApp(c))
            }
            mgr.updateAppWidget(id, v)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_INCREMENT || intent.action == ACTION_DECREMENT) {
            val d = Widgets.data(context)
            val step = if (intent.action == ACTION_INCREMENT) 15 else -15
            val m = (d.getInt("widget_selected_duration", 15) + step).coerceIn(15, 180)
            d.edit().putInt("widget_selected_duration", m).apply()
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .edit().putInt("flutter.last_selected_duration", m).apply()
            val mgr = AppWidgetManager.getInstance(context)
            mgr.getAppWidgetIds(android.content.ComponentName(context, TimerWidgetProvider::class.java))
                .forEach { render(context, mgr, it) }
            return
        }
        super.onReceive(context, intent)
    }

    override fun onAppWidgetOptionsChanged(c: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle) {
        render(c, mgr, id)
    }

    override fun onUpdate(c: Context, mgr: AppWidgetManager, ids: IntArray, widgetData: SharedPreferences) {
        ids.forEach { render(c, mgr, it) }
    }
}
