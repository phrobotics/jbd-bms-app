import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum WidgetThemeStyle { dark, light, translucent }

enum WidgetLayoutStyle { compact, detailed }

enum WidgetUpdateInterval {
  seconds5(5, '5s'),
  seconds15(15, '15s'),
  seconds30(30, '30s'),
  minute1(60, '1 min'),
  manual(0, 'Manual only');

  const WidgetUpdateInterval(this.seconds, this.label);
  final int seconds;
  final String label;

  static WidgetUpdateInterval fromSeconds(int seconds) {
    return WidgetUpdateInterval.values.firstWhere(
      (value) => value.seconds == seconds,
      orElse: () => WidgetUpdateInterval.seconds15,
    );
  }
}

class WidgetAccent {
  const WidgetAccent(this.id, this.label, this.color);

  final String id;
  final String label;
  final Color color;

  static const presets = <WidgetAccent>[
    WidgetAccent('green', 'Green', Color(0xFF1F8A4C)),
    WidgetAccent('cyan', 'Cyan', Color(0xFF06B6D4)),
    WidgetAccent('blue', 'Blue', Color(0xFF3B82F6)),
    WidgetAccent('amber', 'Amber', Color(0xFFF59E0B)),
    WidgetAccent('violet', 'Violet', Color(0xFF8B5CF6)),
  ];

  static WidgetAccent byId(String? id) {
    return presets.firstWhere(
      (accent) => accent.id == id,
      orElse: () => presets.first,
    );
  }
}

/// Persisted home-screen widget appearance and live-sync options.
class WidgetSettings {
  const WidgetSettings({
    this.theme = WidgetThemeStyle.dark,
    this.opacity = 0.92,
    this.accentId = 'green',
    this.showVoltage = true,
    this.showCurrent = true,
    this.showPower = true,
    this.showTemperature = true,
    this.showUpdated = true,
    this.layout = WidgetLayoutStyle.detailed,
    this.liveSync = false,
    this.interval = WidgetUpdateInterval.seconds15,
  });

  final WidgetThemeStyle theme;
  final double opacity;
  final String accentId;
  final bool showVoltage;
  final bool showCurrent;
  final bool showPower;
  final bool showTemperature;
  final bool showUpdated;
  final WidgetLayoutStyle layout;
  final bool liveSync;
  final WidgetUpdateInterval interval;

  WidgetAccent get accent => WidgetAccent.byId(accentId);

  WidgetSettings copyWith({
    WidgetThemeStyle? theme,
    double? opacity,
    String? accentId,
    bool? showVoltage,
    bool? showCurrent,
    bool? showPower,
    bool? showTemperature,
    bool? showUpdated,
    WidgetLayoutStyle? layout,
    bool? liveSync,
    WidgetUpdateInterval? interval,
  }) {
    return WidgetSettings(
      theme: theme ?? this.theme,
      opacity: opacity ?? this.opacity,
      accentId: accentId ?? this.accentId,
      showVoltage: showVoltage ?? this.showVoltage,
      showCurrent: showCurrent ?? this.showCurrent,
      showPower: showPower ?? this.showPower,
      showTemperature: showTemperature ?? this.showTemperature,
      showUpdated: showUpdated ?? this.showUpdated,
      layout: layout ?? this.layout,
      liveSync: liveSync ?? this.liveSync,
      interval: interval ?? this.interval,
    );
  }

  Map<String, String> toPrefs() {
    return {
      'theme': theme.name,
      'opacity': opacity.toStringAsFixed(2),
      'accent': accentId,
      'show_voltage': showVoltage ? 'true' : 'false',
      'show_current': showCurrent ? 'true' : 'false',
      'show_power': showPower ? 'true' : 'false',
      'show_temp': showTemperature ? 'true' : 'false',
      'show_updated': showUpdated ? 'true' : 'false',
      'layout': layout.name,
      'live_sync': liveSync ? 'true' : 'false',
      'interval_s': '${interval.seconds}',
    };
  }

  factory WidgetSettings.fromPrefs(SharedPreferences prefs) {
    String read(String key, [String fallback = '']) =>
        prefs.getString('ph_widget_$key') ?? fallback;

    return WidgetSettings(
      theme: WidgetThemeStyle.values.firstWhere(
        (value) => value.name == read('theme', 'dark'),
        orElse: () => WidgetThemeStyle.dark,
      ),
      opacity: (double.tryParse(read('opacity', '0.92')) ?? 0.92).clamp(
        0.35,
        1.0,
      ),
      accentId: read('accent', 'green'),
      showVoltage: read('show_voltage', 'true') != 'false',
      showCurrent: read('show_current', 'true') != 'false',
      showPower: read('show_power', 'true') != 'false',
      showTemperature: read('show_temp', 'true') != 'false',
      showUpdated: read('show_updated', 'true') != 'false',
      layout: WidgetLayoutStyle.values.firstWhere(
        (value) => value.name == read('layout', 'detailed'),
        orElse: () => WidgetLayoutStyle.detailed,
      ),
      liveSync: read('live_sync', 'false') == 'true',
      interval: WidgetUpdateInterval.fromSeconds(
        int.tryParse(read('interval_s', '15')) ?? 15,
      ),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in toPrefs().entries) {
      await prefs.setString('ph_widget_${entry.key}', entry.value);
    }
  }
}
