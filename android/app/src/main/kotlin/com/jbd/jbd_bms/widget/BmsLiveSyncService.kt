package com.jbd.jbd_bms.widget

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import com.jbd.jbd_bms.MainActivity
import com.jbd.jbd_bms.R

class BmsLiveSyncService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var intervalMs = 15_000L

    private val tick = object : Runnable {
        override fun run() {
            WidgetBridge.requestRefresh("liveSyncTick")
            BmsWidgetProvider.updateAll(this@BmsLiveSyncService)
            refreshNotification(this@BmsLiveSyncService)
            if (intervalMs > 0L) {
                handler.postDelayed(this, intervalMs)
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val seconds = intent?.getIntExtra(EXTRA_INTERVAL, 15) ?: 15
        intervalMs = if (seconds <= 0) 0L else seconds * 1000L
        startInForeground()
        handler.removeCallbacks(tick)
        if (intervalMs > 0L) {
            handler.postDelayed(tick, intervalMs)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        running = false
        super.onDestroy()
    }

    private fun startInForeground() {
        ensureChannel(this)
        val notification = buildNotification(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        private const val CHANNEL_ID = "ph_b_pack_live_sync_lock"
        private const val NOTIFICATION_ID = 42
        const val EXTRA_INTERVAL = "intervalSeconds"

        @Volatile
        var running: Boolean = false
            private set

        fun start(context: Context, intervalSeconds: Int) {
            val intent = Intent(context, BmsLiveSyncService::class.java)
                .putExtra(EXTRA_INTERVAL, intervalSeconds)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, BmsLiveSyncService::class.java))
        }

        fun refreshNotification(context: Context) {
            if (!running) return
            ensureChannel(context)
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, buildNotification(context))
        }

        private fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "PH B Pack live battery",
                NotificationManager.IMPORTANCE_LOW,
            )
            channel.description = "Shows live BMS percentage, voltage, and status on the lock screen"
            channel.setSound(null, null)
            channel.enableVibration(false)
            channel.setShowBadge(false)
            channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            manager.createNotificationChannel(channel)
        }

        private fun buildNotification(context: Context): Notification {
            val launch = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val summary = liveSummary(context)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            builder
                .setContentTitle("PH B Pack")
                .setContentText(summary)
                .setStyle(Notification.BigTextStyle().bigText(summary))
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentIntent(launch)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(true)
                .setCategory(Notification.CATEGORY_STATUS)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                builder.setPriority(Notification.PRIORITY_LOW)
            }
            return builder.build()
        }

        private fun liveSummary(context: Context): String {
            val data = WidgetStore.read(context)
            val updatedMs = WidgetStore.get(data, "updated_ms", "0").toLongOrNull() ?: 0L
            val hasReading = updatedMs > 0L
            val linkState = WidgetStore.get(data, "link_state").ifEmpty {
                if (WidgetStore.flag(data, "connected", false)) "live" else "disconnected"
            }
            val live = linkState == "live"
            val reconnecting = linkState == "reconnecting"
            val charging = live && WidgetStore.flag(data, "charging", false)
            val discharging = live && WidgetStore.flag(data, "discharging", false)
            val status = when {
                reconnecting -> "Reconnecting"
                !live -> "Disconnected"
                charging -> "Charging"
                discharging -> "Discharging"
                else -> "Idle"
            }
            if (!hasReading) {
                return "Watching the last connected battery pack"
            }
            val soc = WidgetStore.get(data, "soc", "0").toIntOrNull()?.coerceIn(0, 100) ?: 0
            val voltage = WidgetStore.get(data, "voltage", "--")
            return "$soc% • $voltage V • $status"
        }
    }
}
