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
    final showEta = eta != '--';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.08)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showVoltage =
              settings.showVoltage && constraints.maxWidth >= 300;
          final showEtaNow =
              showEta && (constraints.maxWidth >= 360 || !showVoltage);
          return Column(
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
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${display.socPercent}%',
                    style: TextStyle(
                      color: socColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                  if (display.charging) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.bolt, size: 14, color: settings.accent.color),
                  ],
                  if (showVoltage) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${display.voltageV.toStringAsFixed(2)} V',
                      style: TextStyle(
                        color: fg,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: badgeColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  if (showEtaNow) ...[
                    const SizedBox(width: 8),
                    Text(
                      eta,
                      style: TextStyle(
                        color: fg,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(Icons.refresh, size: 16, color: muted),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: display.socPercent / 100,
                  color: socColor,
                  backgroundColor: fg.withValues(alpha: 0.12),
                ),
              ),
            ],
          );
        },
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
