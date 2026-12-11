package com.donow.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var foregroundAppSink: EventChannel.EventSink? = null
    private var appReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // existing channel — exact alarm permission
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "donow/permissions")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkExactAlarms" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val alarmManager = getSystemService(android.app.AlarmManager::class.java)
                            result.success(alarmManager.canScheduleExactAlarms())
                        } else {
                            result.success(true)
                        }
                    }
                    "requestExactAlarms" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val alarmManager = getSystemService(android.app.AlarmManager::class.java)
                            if (alarmManager.canScheduleExactAlarms()) {
                                result.success(true)
                            } else {
                                val intent = Intent(
                                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:$packageName")
                                )
                                startActivity(intent)
                                result.success(false)
                            }
                        } else {
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // method channel — check permission + open settings + bring app to front
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "donow/distraction")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAccessibilityEnabled" -> {
                        result.success(isAccessibilityEnabled())
                    }
                    "requestAccessibilityPermission" -> {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        startActivity(intent)
                        result.success(null)
                    }
                    "bringAppToFront" -> {
                        val intent = packageManager.getLaunchIntentForPackage(packageName)
                        if (intent != null) {
                            intent.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                            startActivity(intent)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // event channel — streams foreground package names to Flutter in real time
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "donow/foreground_app")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    foregroundAppSink = sink
                    registerAppReceiver()
                }
                override fun onCancel(arguments: Any?) {
                    foregroundAppSink = null
                    unregisterAppReceiver()
                }
            })
    }

    private fun registerAppReceiver() {
        appReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                val pkg = intent?.getStringExtra(DoNowAccessibilityService.EXTRA_PACKAGE)
                if (!pkg.isNullOrBlank()) {
                    foregroundAppSink?.success(pkg)
                }
            }
        }
        val filter = IntentFilter(DoNowAccessibilityService.ACTION_FOREGROUND_APP)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(appReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(appReceiver, filter)
        }
    }

    private fun unregisterAppReceiver() {
        appReceiver?.let {
            try { unregisterReceiver(it) } catch (_: Exception) {}
            appReceiver = null
        }
    }

    // checks if DoNow's accessibility service is enabled in system settings
    private fun isAccessibilityEnabled(): Boolean {
        val expectedService = "$packageName/${DoNowAccessibilityService::class.java.name}"
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabledServices)
        while (splitter.hasNext()) {
            if (splitter.next().equals(expectedService, ignoreCase = true)) return true
        }
        return false
    }

    override fun onDestroy() {
        unregisterAppReceiver()
        super.onDestroy()
    }
}