package com.donow.app

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.os.IBinder
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class OverlayService : Service() {

    private var windowManager: WindowManager? = null
    private var overlayView: View? = null

    companion object {
        const val ACTION_SHOW = "com.donow.app.SHOW_OVERLAY"
        const val ACTION_HIDE = "com.donow.app.HIDE_OVERLAY"
        const val EXTRA_APP_NAME = "app_name"

        fun show(context: Context, appName: String) {
            val intent = Intent(context, OverlayService::class.java).apply {
                action = ACTION_SHOW
                putExtra(EXTRA_APP_NAME, appName)
            }
            context.startService(intent)
        }

        fun hide(context: Context) {
            val intent = Intent(context, OverlayService::class.java).apply {
                action = ACTION_HIDE
            }
            context.startService(intent)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_SHOW -> {
                val appName = intent.getStringExtra(EXTRA_APP_NAME) ?: "a distracting app"
                showOverlay(appName)
            }
            ACTION_HIDE -> hideOverlay()
        }
        return START_NOT_STICKY
    }

    private fun showOverlay(appName: String) {
        // already showing — just update the text
        if (overlayView != null) {
            overlayView?.findViewById<TextView>(R.id.overlay_subtitle)
                ?.text = "You opened $appName.\nGet back to work."
            return
        }

        // root container — full screen, dark semi-transparent background
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F0000000"))
            setPadding(80, 80, 80, 80)
        }

        // big warning icon text
        val icon = TextView(this).apply {
            text = "🚫"
            textSize = 64f
            gravity = Gravity.CENTER
        }

        val title = TextView(this).apply {
            text = "Stop Procrastinating"
            textSize = 26f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 32, 0, 16)
        }

        val subtitle = TextView(this).apply {
            id = R.id.overlay_subtitle
            text = "You opened $appName.\nGet back to work."
            textSize = 15f
            setTextColor(Color.parseColor("#99FFFFFF"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 48)
            setLineSpacing(0f, 1.4f)
        }

        val btn = Button(this).apply {
            text = "Get Back to Work"
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            setBackgroundColor(Color.parseColor("#EF4444"))
            setPadding(48, 28, 48, 28)

            setOnClickListener {
                // bring DoNow to the front
                val launch = packageManager.getLaunchIntentForPackage(packageName)
                launch?.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK)
                if (launch != null) startActivity(launch)
                hideOverlay()
            }
        }

        root.addView(icon)
        root.addView(title)
        root.addView(subtitle)
        root.addView(btn)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            // NOT_FOCUSABLE so the user can still use the back button
            // WATCH_OUTSIDE_TOUCH so we know when they leave
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.START

        overlayView = root
        windowManager?.addView(root, params)
    }

    private fun hideOverlay() {
        overlayView?.let {
            try { windowManager?.removeView(it) } catch (_: Exception) {}
            overlayView = null
        }
    }

    override fun onDestroy() {
        hideOverlay()
        super.onDestroy()
    }
}