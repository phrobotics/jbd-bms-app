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
    final reconnecting = snapshot.isReconnecting;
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
            statusLabel: 'Live',
            updatedAtMs: 0,
            deviceName: 'PH B Pack',
            linkState: 'live',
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
    final compact = settings.layout == WidgetLayoutStyle.compact;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: fg.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  display.deviceName ?? 'PH B Pack',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Icon(Icons.refresh, size: 18, color: muted),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${display.socPercent}%',
                style: TextStyle(
                  color: socColor,
                  fontSize: compact ? 34 : 40,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
              const SizedBox(width: 10),
              if (display.charging)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: settings.accent.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.bolt, size: 16, color: settings.accent.color),
                      const SizedBox(width: 2),
                      Text(
                        'Charging',
                        style: TextStyle(
                          color: settings.accent.color,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: reconnecting
                            ? const Color(0xFFF59E0B)
                            : live
                            ? const Color(0xFF22C55E)
                            : const Color(0xFF9CA3AF),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      reconnecting
                          ? 'Reconnecting'
                          : live
                          ? 'Live'
                          : 'Disconnected',
                      style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: display.socPercent / 100,
              color: socColor,
              backgroundColor: fg.withValues(alpha: 0.12),
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                if (settings.showVoltage)
                  _Stat(
                    label: 'Voltage',
                    value: '${display.voltageV.toStringAsFixed(2)} V',
                    color: fg,
                    muted: muted,
                  ),
                if (settings.showCurrent)
                  _Stat(
                    label: 'Current',
                    value: '${display.currentA.toStringAsFixed(2)} A',
                    color: fg,
                    muted: muted,
                  ),
                if (settings.showPower)
                  _Stat(
                    label: 'Power',
                    value: '${display.powerW.toStringAsFixed(1)} W',
                    color: fg,
                    muted: muted,
                  ),
                if (settings.showTemperature)
                  _Stat(
                    label: 'Temp',
                    value: () {
                      final temp = display.temperatureC;
                      return temp == null
                          ? '--'
                          : '${temp.toStringAsFixed(1)} °C';
                    }(),
                    color: fg,
                    muted: muted,
                  ),
              ],
            ),
          ],
          if (settings.showUpdated) ...[
            const SizedBox(height: 8),
            Text(
              snapshot.updatedAtMs > 0
                  ? 'Last updated ${_formatTime(snapshot.updatedAtMs)}'
                  : 'Last updated --',
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  static Color _socColor(int soc) {
    if (soc > 50) return const Color(0xFF22C55E);
    if (soc >= 20) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  static String _formatTime(int ms) {
    if (ms <= 0) return '--';
    final time = DateTime.fromMillisecondsSinceEpoch(ms);
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    required this.muted,
  });

  final String label;
  final String value;
  final Color color;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: muted, fontSize: 10)),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
