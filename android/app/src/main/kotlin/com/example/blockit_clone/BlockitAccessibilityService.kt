package com.example.blockit_clone

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject
import es.antonborri.home_widget.HomeWidgetPlugin

class BlockitAccessibilityService : AccessibilityService() {

    companion object {
        var isGeneralBlockingEnabled = false
        var isReelsBlockingEnabled = false
        var instance: BlockitAccessibilityService? = null
        private const val BUFFER_KEY = "flutter.native_reels_free_time_buffer"
    }

    private var overlayView: View? = null
    private val handler = Handler(Looper.getMainLooper())
    private var lastKickoutTime = 0L
    private val relaunchRunnable = Runnable { if (isGeneralBlockingEnabled) relaunchSession() }

    private fun relaunchSession() {
        startActivity(Intent(this, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NO_ANIMATION))
    }

    // Our own app, system UI (shade, dialogs), keyboards and the dialer stay usable mid-session.
    private fun isAllowedDuringSession(pkg: String): Boolean {
        if (pkg == packageName || pkg == "com.android.systemui") return true
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
        if (imm.enabledInputMethodList.any { it.packageName == pkg }) return true
        val telecom = getSystemService(Context.TELECOM_SERVICE) as android.telecom.TelecomManager
        return pkg == telecom.defaultDialerPackage
    }
    
    // Lifecycle properties to capture dynamic focus duration
    private var instagramSessionStart = 0L

    override fun onServiceConnected() {
        instance = this
        isReelsBlockingEnabled = ReelsBlock.isOn(this)
        migrateOldBuffer()
        Widgets.refreshAll(this) // Reels widget leaves its "set up" state
        serviceInfo = serviceInfo.apply {
            eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED or
                         AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED or
                         AccessibilityEvent.TYPE_VIEW_FOCUSED
            feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
            flags = AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS or
                    AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS or
                    AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS
            notificationTimeout = 20
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        val packageName = event.packageName?.toString() ?: return

        if (isGeneralBlockingEnabled && event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            if (isAllowedDuringSession(packageName)) {
                // We (or an allowed window) are in front: cancel any pending relaunch.
                handler.removeCallbacks(relaunchRunnable)
            } else {
                relaunchSession()
                // A later event from the other app (e.g. its animation finishing) can pull it back in
                // front; re-assert shortly after instead of dropping that event.
                handler.removeCallbacks(relaunchRunnable)
                handler.postDelayed(relaunchRunnable, 350L)
                return
            }
        }

        // 1. Reels-free time: only Instagram use while the blocker is on counts
        if (packageName == "com.instagram.android" && isReelsBlockingEnabled) {
            if (instagramSessionStart == 0L) {
                instagramSessionStart = System.currentTimeMillis()
            }
        } else {
            // User navigated completely away from Instagram -> Flush clean accumulated duration
            finalizeCleanInstagramSession()
        }

        if (!isReelsBlockingEnabled || packageName != "com.instagram.android") return

        val root = rootInActiveWindow ?: return
        val now = System.currentTimeMillis()
        if (now - lastKickoutTime < 1200L) {
            return
        }

        var hasVisibleClipsLayout = false
        val clipsLayoutNodes = root.findAccessibilityNodeInfosByViewId("com.instagram.android:id/root_clips_layout")
        if (!clipsLayoutNodes.isNullOrEmpty()) {
            for (node in clipsLayoutNodes) {
                if (node.isVisibleToUser) {
                    hasVisibleClipsLayout = true
                    break
                }
            }
        }

        var isReelsTabSelected = false
        val clipsTabNodes = root.findAccessibilityNodeInfosByViewId("com.instagram.android:id/clips_tab")
        if (!clipsTabNodes.isNullOrEmpty()) {
            for (node in clipsTabNodes) {
                if (node.isSelected && node.isVisibleToUser) {
                    isReelsTabSelected = true
                    break
                }
            }
        }

        var isReelsTextTabActive = false
        val reelsTextNodes = root.findAccessibilityNodeInfosByText("Reels")
        if (!reelsTextNodes.isNullOrEmpty()) {
            for (node in reelsTextNodes) {
                if (node.isSelected && node.isVisibleToUser) {
                    isReelsTextTabActive = true
                    break
                }
            }
        }

        // Trigger safe kickout if any visible Reels signature matches
        if (hasVisibleClipsLayout || isReelsTabSelected || isReelsTextTabActive) {
            lastKickoutTime = now
            Log.d("Blockit", "Active Reels signature verified -> Executing Home Tab redirection")
            
            // Intercepted by a Reel -> Finalize and save clean time accumulated up to this exact second
            finalizeCleanInstagramSession()

            showReelsBlockedOverlay()
            val redirectedSuccessfully = navigateToHomeTab(root)
            
            if (!redirectedSuccessfully) {
                Log.d("Blockit", "Home tab not interactable, dropping immersive sheet via system back action")
                performGlobalAction(GLOBAL_ACTION_BACK)
            }
        }
    }

    private fun finalizeCleanInstagramSession() {
        if (instagramSessionStart == 0L) return
        
        val elapsedMs = System.currentTimeMillis() - instagramSessionStart
        instagramSessionStart = 0L // Reset immediately to prevent looping conditions
        
        // Log clean sessions if they lasted for longer than 10 seconds to screen out accidental launches
        if (elapsedMs >= 10000L) {
            val minutesEarned = (elapsedMs / 1000L / 60L).toInt().coerceAtLeast(1)
            commitCleanTimeToBuffer(minutesEarned)
        }
    }

    // Flutter's shared_preferences file (keys prefixed "flutter."), which is where Dart's
    // LocalStorageService.syncNativeReelsFreeTimeBuffer reads the buffer from.
    private fun flutterPrefs() =
        applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    /** Older builds wrote the buffer to the home_widget prefs, which Dart never read; move it over. */
    private fun migrateOldBuffer() {
        val old = HomeWidgetPlugin.getData(applicationContext)
        val stale = JSONArray(old.getString("native_reels_free_time_buffer", "[]") ?: "[]")
        if (stale.length() == 0) return
        val prefs = flutterPrefs()
        val merged = JSONArray(prefs.getString(BUFFER_KEY, "[]") ?: "[]")
        for (i in 0 until stale.length()) merged.put(stale.getJSONObject(i))
        prefs.edit().putString(BUFFER_KEY, merged.toString()).commit()
        old.edit().remove("native_reels_free_time_buffer").apply()
    }

    private fun commitCleanTimeToBuffer(minutes: Int) {
        try {
            val prefs = flutterPrefs()
            val currentBufferJson = prefs.getString(BUFFER_KEY, "[]") ?: "[]"
            val jsonArray = JSONArray(currentBufferJson)
            
            val recordObject = JSONObject().apply {
                put("durationMinutes", minutes)
                put("timestamp", System.currentTimeMillis())
            }
            jsonArray.put(recordObject)
            
            prefs.edit().putString(BUFFER_KEY, jsonArray.toString()).apply()
            Log.d("Blockit", "Successfully cached $minutes clean reels-free minutes to disk buffer")
        } catch (e: Exception) {
            Log.e("Blockit", "Failed to compile native time buffer map array: ${e.message}")
        }
    }

    private fun navigateToHomeTab(root: AccessibilityNodeInfo): Boolean {
        val homeViewIds = arrayOf(
            "com.instagram.android:id/feed_tab",
            "com.instagram.android:id/tab_home",
            "com.instagram.android:id/home_tab"
        )
        for (id in homeViewIds) {
            val nodes = root.findAccessibilityNodeInfosByViewId(id)
            if (!nodes.isNullOrEmpty()) {
                for (node in nodes) {
                    if (node.isVisibleToUser && performClick(node)) {
                        // Restart clean tracking loop since they are safely back on the home feed
                        instagramSessionStart = System.currentTimeMillis()
                        return true
                    }
                }
            }
        }

        val homeTextLabels = arrayOf("Home", "Feed")
        for (label in homeTextLabels) {
            val nodes = root.findAccessibilityNodeInfosByText(label)
            if (!nodes.isNullOrEmpty()) {
                for (node in nodes) {
                    if (node.isVisibleToUser && performClick(node)) {
                        instagramSessionStart = System.currentTimeMillis()
                        return true
                    }
                }
            }
        }
        return false
    }

    private fun performClick(node: AccessibilityNodeInfo?): Boolean {
        var current = node
        while (current != null) {
            if (current.isClickable) {
                return current.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            }
            current = current.parent
        }
        return false
    }

    private fun showReelsBlockedOverlay() {
        try {
            removeOverlay()
            val inflater = LayoutInflater.from(this)
            overlayView = inflater.inflate(R.layout.reels_blocked_overlay, null)

            val today = Widgets.reelsFreeMinutesToday(this)
            overlayView?.findViewById<View>(R.id.overlay_stat)?.visibility = if (today > 0) View.VISIBLE else View.GONE
            overlayView?.findViewById<android.widget.TextView>(R.id.overlay_stat_value)?.text = Widgets.formatMinutes(today)

            val openAppButton = overlayView?.findViewById<View>(R.id.btn_open_blockit)
            openAppButton?.setOnClickListener {
                removeOverlay()
                val launchIntent = packageManager.getLaunchIntentForPackage("com.example.blockit_clone")
                if (launchIntent != null) {
                    launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    startActivity(launchIntent)
                }
            }

            val dismissButton = overlayView?.findViewById<View>(R.id.btn_dismiss_overlay)
            dismissButton?.setOnClickListener {
                removeOverlay()
            }

            val params = WindowManager.LayoutParams().apply {
                type = WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
                format = PixelFormat.TRANSLUCENT
                flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                width = WindowManager.LayoutParams.MATCH_PARENT
                height = WindowManager.LayoutParams.MATCH_PARENT
                gravity = Gravity.CENTER
            }
            (getSystemService(WINDOW_SERVICE) as WindowManager).addView(overlayView, params)

            // Same entrance as the app's FadeSlideIn: fade in while rising 24dp, ease-out cubic.
            overlayView?.alpha = 0f
            overlayView?.animate()?.alpha(1f)?.setDuration(220)?.start()
            overlayView?.findViewById<View>(R.id.overlay_content)?.apply {
                translationY = 24 * resources.displayMetrics.density
                animate().translationY(0f).setDuration(380)
                    .setInterpolator(android.view.animation.PathInterpolator(0.33f, 1f, 0.68f, 1f)).start()
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun removeOverlay() {
        try {
            overlayView?.let {
                it.findViewById<View>(R.id.btn_open_blockit)?.setOnClickListener(null)
                it.findViewById<View>(R.id.btn_dismiss_overlay)?.setOnClickListener(null)
                (getSystemService(WINDOW_SERVICE) as WindowManager).removeView(it)
                overlayView = null
            }
        } catch (_: Exception) {}
    }

    override fun onInterrupt() {
        finalizeCleanInstagramSession()
    }

    override fun onDestroy() {
        finalizeCleanInstagramSession()
        removeOverlay()
        instance = null
        super.onDestroy()
    }
}