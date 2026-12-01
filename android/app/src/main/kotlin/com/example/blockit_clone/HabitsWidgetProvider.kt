package com.example.blockit_clone

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.DateFormat
import java.util.Calendar

/**
 * "Habits" widget: today's progress, plus up to four habits (as many as fit) with a Done button.
 * 1 row tall shows only progress and the next habit.
 */
class HabitsWidgetProvider : AppWidgetProvider() {

    companion object {
        private val ROWS = intArrayOf(R.id.row_0, R.id.row_1, R.id.row_2, R.id.row_3)
        private val DOTS = intArrayOf(R.id.row_0_dot, R.id.row_1_dot, R.id.row_2_dot, R.id.row_3_dot)
        private val NAMES = intArrayOf(R.id.row_0_name, R.id.row_1_name, R.id.row_2_name, R.id.row_3_name)
        private val TIMES = intArrayOf(R.id.row_0_time, R.id.row_1_time, R.id.row_2_time, R.id.row_3_time)
        private val DONES = intArrayOf(R.id.row_0_done, R.id.row_1_done, R.id.row_2_done, R.id.row_3_done)

        private enum class State { DONE, FAILED, NOW, MISSED, UPCOMING }

        // day = the day this window belongs to (yesterday's while a past-midnight window is still open).
        private class Item(val h: JSONObject, val state: State, val startMs: Long, val day: String) {
            val startMin: Int get() = h.getInt("startHour") * 60 + h.getInt("startMinute")
            val id: String get() = h.getString("id")
            val name: String get() = h.getString("name")
        }

        private fun today(c: Context): List<Item> {
            val now = System.currentTimeMillis()
            return HabitAlarms.activeHabits(c).map { h ->
                val day = HabitAlarms.currentDay(h)
                val end = HabitAlarms.windowEnd(h, day)
                val start = end - h.getInt("durationMinutes") * 60000L
                fun has(f: String) = h.optJSONArray(f)?.let { a -> (0 until a.length()).any { a.getString(it) == day } } == true
                val state = when {
                    has("completedDays") -> State.DONE
                    has("failedDays") -> State.FAILED
                    now in start until end -> State.NOW
                    now >= end -> State.MISSED
                    else -> State.UPCOMING
                }
                Item(h, state, start, day)
            }.sortedBy { it.startMs }
        }

        private fun time(min: Int): String {
            val cal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, min / 60); set(Calendar.MINUTE, min % 60)
            }
            return DateFormat.getTimeInstance(DateFormat.SHORT).format(cal.time)
        }

        fun render(c: Context, mgr: AppWidgetManager, id: Int) {
            val (_, h) = Widgets.sizeDp(mgr, id)
            val v = RemoteViews(c.packageName, R.layout.widget_habits)
            val items = today(c)
            val done = items.count { it.state == State.DONE }
            val pending = items.filter { it.state == State.NOW || it.state == State.UPCOMING }

            v.setTextViewText(R.id.habits_count, if (items.isEmpty()) "" else "$done/${items.size}")
            v.setProgressBar(R.id.habits_progress, 100, if (items.isEmpty()) 0 else done * 100 / items.size, false)
            v.setTextViewText(R.id.habits_next, when {
                items.isEmpty() -> "Add a habit in Blockit to track it here"
                pending.isEmpty() -> if (done == items.size) "All done for today" else "Nothing left today"
                pending[0].state == State.NOW -> "On now: ${pending[0].name}"
                else -> "Next: ${pending[0].name} · ${time(pending[0].startMin)}"
            })

            // Header ~62dp, each row 46dp. Prefer showing what's still to do when not all fit.
            val fit = if (h <= 0) 2 else ((h - 62) / 46).coerceIn(0, ROWS.size)
            val shown = (pending + items.filter { it !in pending }).take(fit).sortedBy { it.startMs }
            v.setViewVisibility(R.id.habits_next, if (shown.isEmpty() || items.isEmpty()) View.VISIBLE else View.GONE)

            for (i in ROWS.indices) {
                val it = shown.getOrNull(i)
                v.setViewVisibility(ROWS[i], if (it == null) View.GONE else View.VISIBLE)
                if (it == null) continue
                v.setTextViewText(NAMES[i], it.name)
                v.setInt(DOTS[i], "setColorFilter", when (it.state) {
                    State.DONE -> Widgets.GREEN
                    State.NOW -> Widgets.PEACH
                    State.FAILED, State.MISSED -> Widgets.RED
                    State.UPCOMING -> Widgets.MUTED
                })
                val (label, color) = when (it.state) {
                    State.DONE -> "Done" to Widgets.GREEN
                    State.FAILED, State.MISSED -> "Missed" to Widgets.RED
                    State.NOW -> "Now" to Widgets.PEACH
                    else -> time(it.startMin) to Widgets.MUTED
                }
                v.setTextViewText(TIMES[i], label)
                v.setTextColor(TIMES[i], color)
                // Done early or during the window is fine; once the window has closed it can't be ticked.
                val canMark = it.state == State.UPCOMING || it.state == State.NOW
                v.setViewVisibility(DONES[i], if (canMark) View.VISIBLE else View.GONE)
                if (canMark) {
                    v.setOnClickPendingIntent(DONES[i], PendingIntent.getBroadcast(c, it.id.hashCode(),
                        Intent(c, HabitAlarmReceiver::class.java).setAction(HabitAlarmReceiver.ACTION_DONE)
                            .putExtra("id", it.id).putExtra("day", it.day),
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                }
            }
            v.setOnClickPendingIntent(R.id.widget_root, Widgets.openApp(c))
            mgr.updateAppWidget(id, v)
        }
    }

    override fun onUpdate(c: Context, mgr: AppWidgetManager, ids: IntArray) = ids.forEach { render(c, mgr, it) }

    override fun onAppWidgetOptionsChanged(c: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle) =
        render(c, mgr, id)
}
