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
import com.jbd.jbd_bms.MainActivity
import com.jbd.jbd_bms.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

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
            val options = manager.getAppWidgetOptions(widgetId)
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val compactPref = WidgetStore.get(data, "layout", "detailed") == "compact"
            val compact = compactPref || minWidth < 180 || minHeight < 120
            val layout = if (compact) R.layout.widget_bms_compact else R.layout.widget_bms_detailed
            try {
                val views = RemoteViews(context.packageName, layout)
                bind(context, views, data, compact)
                manager.updateAppWidget(widgetId, views)
            } catch (_: Exception) {
                val fallback = RemoteViews(
                    context.packageName,
                    R.layout.widget_bms_compact,
                )
                fallback.setTextViewText(R.id.widget_title, "Ph")
                fallback.setTextViewText(R.id.widget_soc, "--%")
                fallback.setTextViewText(R.id.widget_status, "Disconnected")
                fallback.setTextViewText(R.id.widget_eta, "--")
                manager.updateAppWidget(widgetId, fallback)
            }
        }

        private fun bind(
            context: Context,
            views: RemoteViews,
            data: Map<String, String>,
            compact: Boolean,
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
            val socColor = when {
                soc > 50 -> Color.parseColor("#22C55E")
                soc >= 20 -> Color.parseColor("#F59E0B")
                else -> Color.parseColor("#EF4444")
            }
            val statusLabel = when {
                reconnecting -> "Reconnecting"
                !live -> "Disconnected"
                charging -> "Charging"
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
            views.setTextColor(R.id.widget_soc, socColor)
            views.setTextColor(R.id.widget_status, statusColor)
            views.setTextViewText(R.id.widget_title, "Ph")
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
            val currentText = if (hasReading) {
                "${WidgetStore.get(data, "current", "--")} A"
            } else {
                "-- A"
            }
            val showVoltage = WidgetStore.flag(data, "show_voltage")
            views.setViewVisibility(
                R.id.widget_voltage_block,
                if (showVoltage) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_voltage_label, muted)
            views.setTextColor(R.id.widget_voltage, fg)
            views.setTextViewText(R.id.widget_voltage, voltageText)
            views.setTextColor(R.id.widget_eta_label, muted)
            views.setTextColor(R.id.widget_eta, fg)
            views.setTextViewText(
                R.id.widget_eta,
                if (hasReading) etaLabel(data, charging) else "--",
            )
            if (!compact) {
                bindStat(
                    views, R.id.widget_current, R.id.widget_current_label,
                    WidgetStore.flag(data, "show_current"),
                    "Current",
                    currentText,
                    fg, muted,
                )
                bindStat(
                    views, R.id.widget_power, R.id.widget_power_label,
                    WidgetStore.flag(data, "show_power"),
                    "Power",
                    if (hasReading) "${WidgetStore.get(data, "power", "--")} W" else "--",
                    fg, muted,
                )
                bindStat(
                    views, R.id.widget_temp, R.id.widget_temp_label,
                    WidgetStore.flag(data, "show_temp"),
                    "Temp",
                    if (!hasReading) {
                        "--"
                    } else {
                        val temp = WidgetStore.get(data, "temp")
                        if (temp.isEmpty()) "--" else "$temp °C"
                    },
                    fg, muted,
                )
            }

            val showUpdated = WidgetStore.flag(data, "show_updated")
            views.setViewVisibility(
                R.id.widget_updated,
                if (showUpdated) View.VISIBLE else View.GONE,
            )
            views.setTextColor(R.id.widget_updated, muted)
            views.setTextViewText(
                R.id.widget_updated,
                when {
                    reconnecting && updatedMs > 0L ->
                        "Out of range · Last updated ${formatTime(updatedMs)}"
                    updatedMs <= 0L -> "Last updated --"
                    else -> "Last updated ${formatTime(updatedMs)}"
                },
            )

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

        private fun bindStat(
            views: RemoteViews,
            valueId: Int,
            labelId: Int,
            visible: Boolean,
            label: String,
            value: String,
            fg: Int,
            muted: Int,
        ) {
            val visibility = if (visible) View.VISIBLE else View.GONE
            views.setViewVisibility(valueId, visibility)
            views.setViewVisibility(labelId, visibility)
            views.setTextViewText(labelId, label)
            views.setTextViewText(valueId, value)
            views.setTextColor(labelId, muted)
            views.setTextColor(valueId, fg)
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

        private fun formatTime(ms: Long): String {
            return SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(ms))
        }
    }
}
