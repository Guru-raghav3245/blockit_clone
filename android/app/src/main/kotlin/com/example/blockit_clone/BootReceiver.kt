package com.example.blockit_clone

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Re-arms habit alarms after a reboot or app update (alarms are wiped by both). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = HabitAlarms.scheduleAll(context)
}
