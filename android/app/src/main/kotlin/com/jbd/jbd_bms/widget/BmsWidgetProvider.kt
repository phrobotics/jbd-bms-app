package com.jbd.jbd_bms.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import com.jbd.jbd_bms.MainActivity
import com.jbd.jbd_bms.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class BmsWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            updateWidget(context, appWidgetManager, id)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        updateWidget(context, appWidgetManager, appWidgetId)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            WidgetBridge.requestRefresh("refreshRequested")
            updateAll(context)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.jbd.jbd_bms.WIDGET_REFRESH"

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, BmsWidgetProvider::class.java),
            )
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            widgetId: Int,
        ) {
            val data = WidgetStore.read(context)
            val layoutRes = layoutId(data)
            try {
                val views = RemoteViews(context.packageName, layoutRes)
                bind(context, views, data)
                manager.updateAppWidget(widgetId, views)
            } catch (_: Exception) {
                val fallback = RemoteViews(
                    context.packageName,
                    layoutRes,
                )
                fallback.setTextViewText(R.id.widget_title, "PH B Pack")
                fallback.setTextViewText(R.id.widget_soc, "--%")
                fallback.setTextViewText(R.id.widget_status, "Disconnected")
                fallback.setTextViewText(R.id.widget_voltage, "-- V")
                fallback.setTextViewText(R.id.widget_eta, "--")
                manager.updateAppWidget(widgetId, fallback)
            }
        }

        private fun layoutId(data: Map<String, String>): Int {
            return if (WidgetStore.get(data, "layout", "detailed") == "compact") {
                R.layout.widget_bms_compact
            } else {
                R.layout.widget_bms_detailed
            }
        }

        private fun bind(
            context: Context,
            views: RemoteViews,
            data: Map<String, String>,
        ) {
            val linkState = WidgetStore.get(data, "link_state").ifEmpty {
                if (WidgetStore.flag(data, "connected", false)) "live" else "disconnected"
            }
            val live = linkState == "live"
            val reconnecting = linkState == "reconnecting"
            val updatedMs = WidgetStore.get(data, "updated_ms", "0").toLongOrNull() ?: 0L
            val hasReading = updatedMs > 0L
            val soc = WidgetStore.get(data, "soc", "0").toIntOrNull()?.coerceIn(0, 100) ?: 0
            val charging = live && WidgetStore.flag(data, "charging", false)
            val discharging = live && WidgetStore.flag(data, "discharging", false)
            val theme = WidgetStore.get(data, "theme", "dark")
            val opacity = WidgetStore.get(data, "opacity", "0.92").toFloatOrNull() ?: 0.92f
            val accent = parseColor(WidgetStore.get(data, "accent", "green"))
            val light = theme == "light"
            val fg = if (light) Color.parseColor("#122018") else Color.WHITE
            val muted = if (light) Color.parseColor("#5B6B62") else Color.parseColor("#C5D0C8")
            val statusLabel = when {
                reconnecting -> "Reconnecting"
                !live -> "Disconnected"
                charging -> "⚡ Charging"
                discharging -> "Discharging"
                else -> "Idle"
            }
            val statusColor = when {
                charging -> accent
                discharging -> Color.parseColor("#F59E0B")
                live -> Color.parseColor("#22C55E")
                reconnecting -> Color.parseColor("#F59E0B")
                else -> Color.parseColor("#9CA3AF")
            }
            val deviceName = WidgetStore.get(data, "device")
            val title = if (deviceName.isNotEmpty()) deviceName else "PH B Pack"

            val bg = when (theme) {
                "light" -> Color.parseColor("#F7FAF8")
                "translucent" -> Color.parseColor("#101418")
                else -> Color.parseColor("#12161C")
            }
            val bgAlpha = if (theme == "translucent") {
                (opacity.coerceIn(0.35f, 1f) * 255).toInt()
            } else {
                242
            }
            views.setInt(R.id.widget_bg, "setColorFilter", bg)
            views.setInt(R.id.widget_bg, "setImageAlpha", bgAlpha)
            views.setInt(R.id.widget_refresh, "setColorFilter", muted)
            views.setTextColor(R.id.widget_title, muted)
            views.setTextColor(R.id.widget_soc, accent)
            views.setTextColor(R.id.widget_status, statusColor)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_soc, if (hasReading) "$soc%" else "--%")
            views.setTextViewText(R.id.widget_status, statusLabel)
            views.setViewVisibility(
                R.id.widget_charge_icon,
                if (charging) View.VISIBLE else View.GONE,
            )
            views.setInt(R.id.widget_charge_icon, "setColorFilter", accent)

            views.setViewVisibility(R.id.widget_progress_green, View.GONE)
            views.setViewVisibility(R.id.widget_progress_amber, View.GONE)
            views.setViewVisibility(R.id.widget_progress_red, View.GONE)
            val progressId = when {
                soc > 50 -> R.id.widget_progress_green
                soc >= 20 -> R.id.widget_progress_amber
                else -> R.id.widget_progress_red
            }
            views.setViewVisibility(progressId, View.VISIBLE)
            views.setProgressBar(progressId, 100, if (hasReading) soc else 0, false)

            val voltageText = if (hasReading) {
                "${WidgetStore.get(data, "voltage", "--")} V"
            } else {
                "-- V"
            }
            val showVoltage = WidgetStore.flag(data, "show_voltage")
            views.setViewVisibility(
                R.id.widget_voltage_block,
                if (showVoltage) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_voltage, fg)
            views.setTextViewText(R.id.widget_voltage, voltageText)

            val showUpdated = WidgetStore.flag(data, "show_updated")
            val updatedLabel = if (showUpdated && hasReading) {
                "Updated ${SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(updatedMs))}"
            } else {
                ""
            }
            views.setViewVisibility(
                R.id.widget_updated,
                if (updatedLabel.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_updated, muted)
            views.setTextViewText(R.id.widget_updated, updatedLabel)

            val detailed = WidgetStore.get(data, "layout", "detailed") != "compact"
            val eta = if (hasReading) etaLabel(data, charging) else "--"
            val showEta = detailed && eta != "--"
            views.setViewVisibility(
                R.id.widget_eta,
                if (showEta) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_eta, fg)
            views.setTextViewText(R.id.widget_eta, eta)

            val metrics = if (detailed && hasReading) metricsLabel(data) else ""
            views.setViewVisibility(
                R.id.widget_metrics,
                if (metrics.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_metrics, muted)
            views.setTextViewText(R.id.widget_metrics, metrics)

            val openApp = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("phbpack://realtime"),
            )
            views.setOnClickPendingIntent(R.id.widget_root, openApp)

            val refresh = PendingIntent.getBroadcast(
                context,
                2,
                Intent(context, BmsWidgetProvider::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_refresh, refresh)
        }

        private fun metricsLabel(data: Map<String, String>): String {
            val parts = mutableListOf<String>()
            if (WidgetStore.flag(data, "show_current")) {
                parts.add("${WidgetStore.get(data, "current", "--")} A")
            }
            if (WidgetStore.flag(data, "show_power")) {
                parts.add("${WidgetStore.get(data, "power", "--")} W")
            }
            if (WidgetStore.flag(data, "show_temp")) {
                val temp = WidgetStore.get(data, "temp")
                if (temp.isNotEmpty()) parts.add("$temp °C")
            }
            return parts.joinToString("  •  ")
        }

        private fun etaLabel(data: Map<String, String>, charging: Boolean): String {
            val stored = WidgetStore.get(data, "eta")
            if (stored.isNotEmpty()) return stored
            val current = WidgetStore.get(data, "current", "0").toDoubleOrNull() ?: 0.0
            val residual = WidgetStore.get(data, "residual", "0").toDoubleOrNull() ?: 0.0
            val nominal = WidgetStore.get(data, "nominal", "0").toDoubleOrNull() ?: 0.0
            val rate = kotlin.math.abs(current)
            if (rate < 0.05) return "--"
            val remaining = if (charging) {
                (nominal - residual).coerceIn(0.0, if (nominal > 0) nominal else 0.0)
            } else {
                residual.coerceAtLeast(0.0)
            }
            if (remaining <= 0.0) return if (charging) "Full" else "--"
            val minutes = kotlin.math.round(remaining / rate * 60.0).toInt()
            if (minutes < 1) return "<1m"
            val hours = minutes / 60
            val mins = minutes % 60
            return when {
                hours == 0 -> "${mins}m"
                mins == 0 -> "${hours}h"
                else -> "${hours}h ${mins}m"
            }
        }

        private fun parseColor(accentId: String): Int {
            return when (accentId) {
                "cyan" -> Color.parseColor("#06B6D4")
                "blue" -> Color.parseColor("#3B82F6")
                "amber" -> Color.parseColor("#F59E0B")
                "violet" -> Color.parseColor("#8B5CF6")
                else -> Color.parseColor("#1F8A4C")
            }
        }
    }
}
