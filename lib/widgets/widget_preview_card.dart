import 'package:flutter/material.dart';

import '../models/widget_snapshot.dart';
import '../services/widget_settings.dart';

/// In-app preview of the Android home-screen widget.
class WidgetPreviewCard extends StatelessWidget {
  const WidgetPreviewCard({
    super.key,
    required this.settings,
    required this.snapshot,
  });

  final WidgetSettings settings;
  final WidgetSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final live = snapshot.isLive && !snapshot.isStale();
    final demo = live
        ? snapshot
        : const WidgetSnapshot(
            connected: true,
            socPercent: 76,
            voltageV: 53.20,
            currentA: 8.40,
            powerW: 446.9,
            temperatureC: 26.4,
            charging: true,
            statusLabel: 'Charging',
            updatedAtMs: 0,
            deviceName: 'PH B Pack',
            linkState: 'live',
            residualAh: 76,
            nominalAh: 100,
          );
    final display = live ? snapshot : demo;
    final dark = settings.theme != WidgetThemeStyle.light;
    final bg = switch (settings.theme) {
      WidgetThemeStyle.dark => const Color(0xFF12161C),
      WidgetThemeStyle.light => const Color(0xFFF7FAF8),
      WidgetThemeStyle.translucent =>
        (dark ? const Color(0xFF101418) : Colors.white).withValues(
          alpha: settings.opacity,
        ),
    };
    final fg = settings.theme == WidgetThemeStyle.light
        ? const Color(0xFF122018)
        : Colors.white;
    final muted = fg.withValues(alpha: 0.72);
    final socColor = _socColor(display.socPercent);
    final badge = _badgeLabel(
      live: display.isLive,
      reconnecting: display.isReconnecting,
      charging: display.charging,
      discharging: display.isDischarging,
    );
    final badgeColor = display.charging
        ? settings.accent.color
        : display.isDischarging || display.isReconnecting
        ? const Color(0xFFF59E0B)
        : display.isLive
        ? const Color(0xFF22C55E)
        : const Color(0xFF9CA3AF);
    final title = (display.deviceName == null || display.deviceName!.isEmpty)
        ? 'PH B Pack'
        : display.deviceName!;
    final eta = display.etaLabel;
    final showEta =
        settings.layout == WidgetLayoutStyle.detailed && eta != '--';
    final updated = display.updatedAtMs > 0
        ? TimeOfDay.fromDateTime(
            DateTime.fromMillisecondsSinceEpoch(display.updatedAtMs),
          ).format(context)
        : null;
    final metrics = <String>[
      if (settings.layout == WidgetLayoutStyle.detailed && settings.showCurrent)
        '${display.currentA.toStringAsFixed(2)} A',
      if (settings.layout == WidgetLayoutStyle.detailed && settings.showPower)
        '${display.powerW.toStringAsFixed(1)} W',
      if (settings.layout == WidgetLayoutStyle.detailed &&
          settings.showTemperature &&
          display.temperatureC != null)
        '${display.temperatureC!.toStringAsFixed(1)} °C',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.refresh, size: 18, color: muted),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${display.socPercent}%',
                style: TextStyle(
                  color: settings.accent.color,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              if (display.charging) ...[
                const SizedBox(width: 6),
                Icon(Icons.bolt, size: 16, color: settings.accent.color),
              ],
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  display.charging ? '⚡ $badge' : badge,
                  style: TextStyle(
                    color: badgeColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 10,
              value: display.socPercent / 100,
              color: socColor,
              backgroundColor: fg.withValues(alpha: 0.12),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (settings.showVoltage)
                Text(
                  '${display.voltageV.toStringAsFixed(2)} V',
                  style: TextStyle(
                    color: fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const Spacer(),
              if (settings.showUpdated && updated != null)
                Text(
                  'Updated $updated',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
              if (showEta) ...[
                const SizedBox(width: 8),
                Text(
                  eta,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          if (metrics.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              metrics.join('  •  '),
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  static String _badgeLabel({
    required bool live,
    required bool reconnecting,
    required bool charging,
    required bool discharging,
  }) {
    if (reconnecting) return 'Reconnecting';
    if (!live) return 'Disconnected';
    if (charging) return 'Charging';
    if (discharging) return 'Discharging';
    return 'Idle';
  }

  static Color _socColor(int soc) {
    if (soc > 50) return const Color(0xFF22C55E);
    if (soc >= 20) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }
}
