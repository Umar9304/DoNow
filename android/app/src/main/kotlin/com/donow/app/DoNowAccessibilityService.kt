package com.donow.app

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent

private val DISTRACTING_APPS = setOf(
    "com.instagram.android",
    "com.snapchat.android",
    "com.zhiliaoapp.musically",
    "com.twitter.android",
    "com.facebook.katana",
    "com.reddit.frontpage",
    "com.google.android.youtube",
    "com.whatsapp",
    "com.discord",
    "com.netflix.mediaclient",
    "com.spotify.music",
    "com.pinterest",
    "com.tumblr",
    "com.linkedin.android",
)

private val APP_NAMES = mapOf(
    "com.instagram.android" to "Instagram",
    "com.snapchat.android" to "Snapchat",
    "com.zhiliaoapp.musically" to "TikTok",
    "com.twitter.android" to "Twitter / X",
    "com.facebook.katana" to "Facebook",
    "com.reddit.frontpage" to "Reddit",
    "com.google.android.youtube" to "YouTube",
    "com.whatsapp" to "WhatsApp",
    "com.discord" to "Discord",
    "com.netflix.mediaclient" to "Netflix",
    "com.spotify.music" to "Spotify",
    "com.pinterest" to "Pinterest",
    "com.tumblr" to "Tumblr",
    "com.linkedin.android" to "LinkedIn",
)

class DoNowAccessibilityService : AccessibilityService() {

    private var overlayShowing = false
    private var lastDistractingPkg = ""
    private var overlayShownAt = 0L
    private val handler = Handler(Looper.getMainLooper())

    // after showing the overlay, we lock it for this many ms so window events
    // fired by the distracting app itself can't immediately dismiss it
    private val LOCK_MS = 8000L

    override fun onServiceConnected() {
        val info = AccessibilityServiceInfo()
        info.eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        info.feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
        info.flags = AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS
        info.notificationTimeout = 100
        serviceInfo = info
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg.isBlank()) return

        // always broadcast so the Flutter distraction service still works
        val broadcast = Intent(ACTION_FOREGROUND_APP)
        broadcast.setPackage(packageName)
        broadcast.putExtra(EXTRA_PACKAGE, pkg)
        sendBroadcast(broadcast)

        // only do overlay logic if a session is active
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val sessionActive = prefs.contains("flutter.active_uid")

        if (!sessionActive) {
            if (overlayShowing) dismissOverlay()
            return
        }

        val isOurApp = pkg == packageName
        val isDistracting = DISTRACTING_APPS.contains(pkg)

        when {
            isDistracting -> {
                // show or update overlay
                lastDistractingPkg = pkg
                OverlayService.show(this, APP_NAMES[pkg] ?: pkg)
                overlayShowing = true
                overlayShownAt = System.currentTimeMillis()
            }
            isOurApp && overlayShowing -> {
                // user returned to DoNow — respect the lock so we don't
                // dismiss before the overlay has even rendered
                val elapsed = System.currentTimeMillis() - overlayShownAt
                if (elapsed >= LOCK_MS) {
                    dismissOverlay()
                } else {
                    // dismiss after the lock expires
                    handler.postDelayed({ dismissOverlay() }, LOCK_MS - elapsed)
                }
            }
            // any other package (system UI, launcher etc) — do nothing while
            // overlay is showing so it stays on screen
        }
    }

    private fun dismissOverlay() {
        handler.removeCallbacksAndMessages(null)
        OverlayService.hide(this)
        overlayShowing = false
        lastDistractingPkg = ""
    }

    override fun onInterrupt() {
        dismissOverlay()
    }

    companion object {
        const val ACTION_FOREGROUND_APP = "com.example.donow_ui.FOREGROUND_APP"
        const val EXTRA_PACKAGE = "package"
    }
}