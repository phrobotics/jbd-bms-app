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
            if (intervalMs > 0L) {
                handler.postDelayed(this, intervalMs)
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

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
        super.onDestroy()
    }

    private fun startInForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "PH B Pack live sync",
                NotificationManager.IMPORTANCE_LOW,
            )
            channel.description = "Keeps the home-screen battery widget updated"
            manager.createNotificationChannel(channel)
        }

        val launch = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("PH B Pack — Monitoring BMS")
            .setContentText("Watching the last connected battery pack")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(launch)
            .setOngoing(true)
            .build()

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
        private const val CHANNEL_ID = "ph_b_pack_live_sync"
        private const val NOTIFICATION_ID = 42
        const val EXTRA_INTERVAL = "intervalSeconds"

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
    }
}
