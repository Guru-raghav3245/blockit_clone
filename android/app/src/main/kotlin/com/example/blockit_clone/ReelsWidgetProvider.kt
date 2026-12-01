package com.example.blockit_clone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.widget.RemoteViews
import android.app.PendingIntent

/** "Reels blocker" widget: one tap toggles Instagram Reels blocking. 1x1 = icon + ON/OFF, 2x1+ = full tile. */
class ReelsWidgetProvider : AppWidgetProvider() {

    companion object {
        private const val ACTION_TOGGLE = "com.example.blockit_clone.ACTION_TOGGLE_REELS"

        fun render(c: Context, mgr: AppWidgetManager, id: Int) {
            val (w, _) = Widgets.sizeDp(mgr, id)
            val small = w in 1..99
            val v = RemoteViews(c.packageName, if (small) R.layout.widget_reels_small else R.layout.widget_reels)
            val ready = Widgets.accessibilityEnabled(c)
            val on = ready && ReelsBlock.isOn(c)

            v.setInt(R.id.widget_root, "setBackgroundResource", if (on) R.drawable.widget_bg_on else R.drawable.widget_bg)
            v.setInt(R.id.reels_icon, "setBackgroundResource",
                if (on) R.drawable.widget_icon_box_dark else R.drawable.widget_chip)
            v.setImageViewResource(R.id.reels_icon, if (on) R.drawable.ic_w_shield else R.drawable.ic_w_shield_off)
            v.setInt(R.id.reels_icon, "setColorFilter", if (on) Widgets.PEACH else Widgets.MUTED)
            v.setTextColor(R.id.reels_status, if (on) Widgets.DARK else Widgets.WHITE)

            if (small) {
                v.setTextViewText(R.id.reels_status, if (on) "ON" else "OFF")
            } else {
                v.setTextColor(R.id.reels_label, if (on) Widgets.DARK_MUTED else Widgets.MUTED)
                v.setTextColor(R.id.reels_hint, if (on) Widgets.DARK_MUTED else Widgets.MUTED)
                v.setTextViewText(R.id.reels_status, if (on) "Blocked" else "Allowed")
                v.setTextViewText(R.id.reels_hint, when {
                    !ready -> "Tap to set up"
                    on -> "Tap to allow"
                    else -> "Tap to block"
                })
            }

            // Without the accessibility service blocking can't work, so the tap goes to its settings.
            val tap = if (ready) {
                Widgets.broadcast(c, ReelsWidgetProvider::class.java, ACTION_TOGGLE, 0)
            } else {
                PendingIntent.getActivity(c, 1,
                    Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    PendingIntent.FLAG_IMMUTABLE)
            }
            v.setOnClickPendingIntent(R.id.widget_root, tap)
            mgr.updateAppWidget(id, v)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TOGGLE) {
            ReelsBlock.set(context, !ReelsBlock.isOn(context)) // also re-renders every widget
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(c: Context, mgr: AppWidgetManager, ids: IntArray) = ids.forEach { render(c, mgr, it) }

    override fun onAppWidgetOptionsChanged(c: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle) =
        render(c, mgr, id)
}
