import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../theme/ph_colors.dart';

class ConnectionStatusPill extends StatefulWidget {
  const ConnectionStatusPill({super.key, required this.status});

  final BmsLinkStatus status;

  @override
  State<ConnectionStatusPill> createState() => _ConnectionStatusPillState();
}

class _ConnectionStatusPillState extends State<ConnectionStatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  bool get _shouldPulse =>
      widget.status == BmsLinkStatus.connectedBle ||
      widget.status == BmsLinkStatus.connectedUsb ||
      widget.status == BmsLinkStatus.reconnecting;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (_shouldPulse) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant ConnectionStatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldPulse) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.$1.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.$1.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final glow = _shouldPulse ? 0.45 + (_pulse.value * 0.55) : 1.0;
              return Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.$1.withValues(alpha: glow),
                  shape: BoxShape.circle,
                  boxShadow: _shouldPulse
                      ? [
                          BoxShadow(
                            color: colors.$1.withValues(alpha: 0.45 * glow),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              );
            },
          ),
          const SizedBox(width: 7),
          Text(
            widget.status.label,
            style: TextStyle(
              color: colors.$2,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  (Color, Color) _colors() {
    switch (widget.status) {
      case BmsLinkStatus.connectedUsb:
        return (PhColors.cyan, PhColors.cyan);
      case BmsLinkStatus.connectedBle:
        return (PhColors.emerald, PhColors.emerald);
      case BmsLinkStatus.permissionNeeded:
      case BmsLinkStatus.reconnecting:
        return (PhColors.amber, PhColors.amber);
      case BmsLinkStatus.disconnected:
        return (PhColors.muted, PhColors.muted);
    }
  }
}
