package com.example.blockit_clone

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.BroadcastReceiver
import android.provider.Settings
import android.app.admin.DevicePolicyManager
import android.os.PowerManager
import android.os.BatteryManager
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.blockit/device_admin"
    private val BATTERY_STREAM_CHANNEL = "com.blockit/battery_stream"
    private val NOTIFICATION_STREAM_CHANNEL = "com.blockit/notifications"

    // Habit alarm launches carry habit_start: show over the lock screen and wake the display.
    private fun applyHabitStart(intent: Intent?) {
        if (android.os.Build.VERSION.SDK_INT >= 27 && intent?.getBooleanExtra("habit_start", false) == true) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        applyHabitStart(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        applyHabitStart(intent)
    }

    override fun onStop() {
        if (android.os.Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        }
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Existing MethodChannel Configuration
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
            val adminComponent = ComponentName(this, DeviceAdminReceiver::class.java)

            when (call.method) {
                "startLockTask" -> {
                    // Same approach as the original Blockit: no Lock Task. A foreground service keeps
                    // the process alive and the accessibility service relaunches us whenever the user
                    // leaves, which needs draw-over-apps for background activity starts.
                    if (!Settings.canDrawOverlays(this)) {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            android.net.Uri.parse("package:$packageName")))
                        result.error("OVERLAY_NOT_GRANTED", "Allow display over other apps", null)
                    } else if (!isAccessibilityServiceEnabled()) {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.error("ACCESSIBILITY_NOT_ENABLED", "Enable the Blockit accessibility service", null)
                    } else {
                        startForegroundService(Intent(this, LockService::class.java))
                        BlockitAccessibilityService.isGeneralBlockingEnabled = true
                        BlockitNotificationListenerService.setSessionActive(true)
                        result.success(true)
                    }
                }
                "stopLockTask" -> {
                    BlockitAccessibilityService.isGeneralBlockingEnabled = false
                    BlockitNotificationListenerService.setSessionActive(false)
                    stopService(Intent(this, LockService::class.java))
                    result.success(true)
                }
                "rescheduleHabitAlarms" -> {
                    // ~18 AlarmManager IPCs + a widget update: 20-50ms, enough to drop frames on
                    // the main thread (Flutter's UI runs on it too), so do it in the background.
                    Thread {
                        HabitAlarms.scheduleAll(applicationContext)
                        Widgets.refreshAll(applicationContext)
                    }.start()
                    result.success(true)
                }
                "cancelHabitNudge" -> {
                    // Session already running: drop today's "Are you there?" nudge.
                    val id = call.argument<String>("id") ?: ""
                    (getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager).cancel(
                        android.app.PendingIntent.getBroadcast(this, id.hashCode() * 3 + HabitAlarms.NUDGE,
                            Intent(this, HabitAlarmReceiver::class.java),
                            android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT))
                    result.success(true)
                }
                "cancelHabitAlarm" -> {
                    HabitAlarms.cancel(this, call.argument<String>("id") ?: "")
                    result.success(true)
                }
                "isOverlayGranted" -> result.success(Settings.canDrawOverlays(this))
                "openOverlaySettings" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        android.net.Uri.parse("package:$packageName")))
                    result.success(true)
                }
                "isPostNotificationsGranted" -> result.success(
                    android.os.Build.VERSION.SDK_INT < 33 ||
                    checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
                        android.content.pm.PackageManager.PERMISSION_GRANTED)
                "requestPostNotifications" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 33)
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 7)
                    result.success(true)
                }
                "isDeviceAdminActive" -> {
                    result.success(dpm.isAdminActive(adminComponent))
                }
                "openDeviceAdminSettings" -> {
                    try {
                        val intent = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
                            putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, adminComponent)
                            putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION, "Blockit needs Device Admin to lock your screen during focus sessions.")
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("DEVICE_ADMIN_INTENT_FAILED", e.message, null)
                    }
                }
                "isAccessibilityServiceEnabled" -> {
                    result.success(isAccessibilityServiceEnabled())
                }
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                }
                "turnOffScreen" -> {
                    if (dpm.isAdminActive(adminComponent)) {
                        dpm.lockNow()
                        result.success(true)
                    } else {
                        result.error("ADMIN_REQUIRED", "Device Admin required", null)
                    }
                }
                "wakeScreen" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    val wakeLock = pm.newWakeLock(
                        PowerManager.FULL_WAKE_LOCK or 
                        PowerManager.ACQUIRE_CAUSES_WAKEUP or 
                        PowerManager.ON_AFTER_RELEASE, 
                        "Blockit:WakeScreen"
                    )
                    wakeLock.acquire(3000)
                    result.success(true)
                }
                "enableReelsBlocking" -> {
                    ReelsBlock.set(this, call.argument<Boolean>("enable") ?: false)
                    result.success(true)
                }
                "isReelsBlockingEnabled" -> {
                    result.success(ReelsBlock.isOn(this))
                }
                "isNotificationAccessEnabled" -> {
                    result.success(isNotificationListenerEnabled())
                }
                "openNotificationListenerSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("NOTIF_LISTENER_INTENT_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // ================== NEW: DYNAMIC EVENTCHANNEL BATTERY STREAM ==================
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, BATTERY_STREAM_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                private var batteryReceiver: BroadcastReceiver? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    batteryReceiver = object : BroadcastReceiver() {
                        override fun onReceive(context: Context?, intent: Intent?) {
                            if (intent != null) {
                                val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                                val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                                val percentage = if (level != -1 && scale != 0) (level * 100 / scale) else -1
                                
                                val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                                val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING || 
                                                 status == BatteryManager.BATTERY_STATUS_FULL
                                
                                events?.success(mapOf(
                                    "level" to percentage,
                                    "isCharging" to isCharging
                                ))
                            }
                        }
                    }
                    val filter = IntentFilter(Intent.ACTION_BATTERY_CHANGED)
                    registerReceiver(batteryReceiver, filter)
                }

                override fun onCancel(arguments: Any?) {
                    unregisterReceiver(batteryReceiver)
                    batteryReceiver = null
                }
            }
        )

        // ================== NOTIFICATION FEED STREAM ==================
        BlockitNotificationListenerService.listen(
            EventChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                NOTIFICATION_STREAM_CHANNEL,
            )
        )
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabledServices = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
        return enabledServices.any {
            it.resolveInfo.serviceInfo.packageName == packageName &&
            it.resolveInfo.serviceInfo.name == BlockitAccessibilityService::class.java.name
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        if (enabledListeners.isBlank()) return false
        val component = ComponentName(this, BlockitNotificationListenerService::class.java).flattenToString()
        return enabledListeners.split(":").any { it.equals(component, ignoreCase = true) }
    }
}