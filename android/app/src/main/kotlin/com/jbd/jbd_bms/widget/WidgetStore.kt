package com.jbd.jbd_bms.widget

import android.content.Context
import android.content.SharedPreferences

object WidgetStore {
    private const val PREFS = "ph_b_pack_widget"

    fun prefs(context: Context): SharedPreferences {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    fun save(context: Context, payload: Map<*, *>) {
        val editor = prefs(context).edit()
        for ((key, value) in payload) {
            if (key is String && value != null) {
                editor.putString(key, value.toString())
            }
        }
        editor.apply()
    }

    fun read(context: Context): Map<String, String> {
        val stored = prefs(context).all
        val flutter = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE,
        )
        val homeWidget = context.getSharedPreferences(
            "HomeWidgetPreferences",
            Context.MODE_PRIVATE,
        )
        val keys = listOf(
            "connected", "soc", "voltage", "current", "power", "temp",
            "charging", "status", "updated_ms", "device",
            "theme", "opacity", "accent", "show_voltage", "show_current",
            "show_power", "show_temp", "show_updated", "layout",
            "live_sync", "interval_s", "link_state",
            "residual", "nominal", "eta", "discharging",
        )
        val result = mutableMapOf<String, String>()
        for (key in keys) {
            val native = stored[key]?.toString()
            val fromFlutter = flutter.all["flutter.ph_widget_$key"]?.toString()
            val fromHomeWidget = homeWidget.all[key]?.toString()
            result[key] = native ?: fromHomeWidget ?: fromFlutter ?: ""
        }
        return result
    }

    fun get(data: Map<String, String>, key: String, fallback: String = ""): String {
        val value = data[key]
        return if (value.isNullOrEmpty()) fallback else value
    }

    fun flag(data: Map<String, String>, key: String, fallback: Boolean = true): Boolean {
        val value = data[key]
        if (value.isNullOrEmpty()) return fallback
        return value == "true"
    }
}
