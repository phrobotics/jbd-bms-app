import 'package:flutter/material.dart';

import '../models/connection_mode.dart';

class ConnectionStatusPill extends StatelessWidget {
  const ConnectionStatusPill({super.key, required this.status});

  final BmsLinkStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = _colors(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.$1,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: colors.$2,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  (Color, Color) _colors(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (status) {
      case BmsLinkStatus.connectedUsb:
        return (const Color(0xFF0F6E56), Colors.white);
      case BmsLinkStatus.connectedBle:
        return (scheme.primary, scheme.onPrimary);
      case BmsLinkStatus.permissionNeeded:
        return (const Color(0xFFB45309), Colors.white);
      case BmsLinkStatus.reconnecting:
        return (const Color(0xFFB45309), Colors.white);
      case BmsLinkStatus.disconnected:
        return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    }
  }
}
