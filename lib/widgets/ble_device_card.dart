import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../theme/ph_colors.dart';

class BleDeviceCard extends StatelessWidget {
  const BleDeviceCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.linkState,
    this.likelyBms = true,
    this.outOfRangeMessage,
    this.onConnect,
    this.onDisconnect,
    this.onRetry,
    this.connectKey,
    this.disconnectKey,
  });

  final String title;
  final String subtitle;
  final BleCardLinkState linkState;
  final bool likelyBms;
  final String? outOfRangeMessage;
  final VoidCallback? onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onRetry;
  final Key? connectKey;
  final Key? disconnectKey;

  @override
  Widget build(BuildContext context) {
    final connecting = linkState == BleCardLinkState.connecting;
    final connected = linkState == BleCardLinkState.connected;
    final statusLabel = connecting
        ? 'Connecting...'
        : (connected ? 'Connected' : 'Disconnected');
    final statusColor = connecting
        ? PhColors.amber
        : (connected ? PhColors.emerald : PhColors.muted);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  likelyBms ? Icons.battery_charging_full : Icons.bluetooth,
                  color: likelyBms
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                _StatusBadge(label: statusLabel, color: statusColor),
              ],
            ),
            if (outOfRangeMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                outOfRangeMessage!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: PhColors.amber,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: connecting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : connected
                  ? OutlinedButton(
                      key: disconnectKey,
                      onPressed: onDisconnect,
                      child: const Text('Disconnect'),
                    )
                  : onRetry != null
                  ? FilledButton(onPressed: onRetry, child: const Text('Retry'))
                  : FilledButton(
                      key: connectKey,
                      onPressed: onConnect,
                      child: const Text('Connect'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
