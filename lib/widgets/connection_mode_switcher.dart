import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../services/bms_controller.dart';
import '../theme/ph_colors.dart';
import 'connection_status_pill.dart';

class ConnectionModeSwitcher extends StatelessWidget {
  const ConnectionModeSwitcher({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final BmsController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF10141A) : const Color(0xFFE8EEEA),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: dark ? PhColors.hairline : PhColors.lightHairline,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: _ModePill(
                  selected: controller.connectionMode == BmsLinkMode.ble,
                  icon: Icons.bluetooth,
                  label: 'Bluetooth (BLE)',
                  accent: PhColors.emerald,
                  onTap: controller.connecting
                      ? null
                      : () => controller.setConnectionMode(BmsLinkMode.ble),
                ),
              ),
              Expanded(
                child: _ModePill(
                  selected: controller.connectionMode == BmsLinkMode.usb,
                  icon: Icons.usb,
                  label: 'USB (OTG)',
                  accent: PhColors.cyan,
                  onTap: controller.connecting
                      ? null
                      : () => controller.setConnectionMode(BmsLinkMode.usb),
                ),
              ),
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ConnectionStatusPill(status: controller.linkStatus),
          ),
        ],
      ],
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.selected,
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        boxShadow: selected
            ? [BoxShadow(color: accent.withValues(alpha: 0.18), blurRadius: 10)]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? accent
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? accent
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
