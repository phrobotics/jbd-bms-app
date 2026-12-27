package com.jbd.jbd_bms.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import com.jbd.jbd_bms.MainActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

object WidgetBridge {
    private const val CHANNEL = "ph_b_pack/widget"
    private var channel: MethodChannel? = null
    private var activity: Activity? = null
    private var appContext: Context? = null

    fun attach(activity: Activity, engine: FlutterEngine) {
        this.activity = activity
        this.appContext = activity.applicationContext
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val payload = call.arguments as? Map<*, *>
                    if (payload != null) {
                        WidgetStore.save(activity, payload)
                    }
                    BmsWidgetProvider.updateAll(activity)
                    BmsLiveSyncService.refreshNotification(activity)
                    result.success(null)
                }
                "pinWidget" -> result.success(pinWidget(activity))
                "isPinSupported" -> result.success(isPinSupported(activity))
                "startLiveSync" -> {
                    val interval = when (val raw = call.argument<Any>("intervalSeconds")) {
                        is Int -> raw
                        is Long -> raw.toInt()
                        else -> 15
                    }
                    BmsLiveSyncService.start(activity, interval)
                    result.success(null)
                }
                "stopLiveSync" -> {
                    BmsLiveSyncService.stop(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        activity = null
    }

    fun requestRefresh(reason: String) {
        val current = channel
        if (current != null) {
            current.invokeMethod(reason, null)
            return
        }
        val context = activity ?: appContext ?: return
        BmsWidgetProvider.updateAll(context)
        BmsLiveSyncService.refreshNotification(context)
        if (reason == "refreshRequested") {
            val launch = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            context.startActivity(launch)
        }
    }

    fun isPinSupported(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return AppWidgetManager.getInstance(activity).isRequestPinAppWidgetSupported
    }

    private fun pinWidget(activity: Activity): Boolean {
        if (!isPinSupported(activity)) return false
        val manager = AppWidgetManager.getInstance(activity)
        val provider = ComponentName(activity, BmsWidgetProvider::class.java)
        return manager.requestPinAppWidget(provider, null, null)
    }
}
