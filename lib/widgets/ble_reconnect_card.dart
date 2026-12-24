import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../services/bms_controller.dart';

class BleReconnectControls extends StatelessWidget {
  const BleReconnectControls({
    super.key,
    required this.controller,
    this.onOpenRealtime,
  });

  final BmsController controller;
  final VoidCallback? onOpenRealtime;

  @override
  Widget build(BuildContext context) {
    if (controller.connectionMode == BmsLinkMode.usb &&
        !controller.hasRememberedBle) {
      return const SizedBox.shrink();
    }

    final remembered = controller.rememberedDeviceName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('auto_reconnect_switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Auto-Reconnect'),
          subtitle: Text(
            controller.hasRememberedBle
                ? 'Reconnect to ${remembered ?? controller.rememberedDeviceId} when it comes back in range.'
                : 'Turns on after the first successful Bluetooth pairing.',
          ),
          value: controller.autoReconnectEnabled,
          onChanged: controller.hasRememberedBle || controller.autoReconnectEnabled
              ? (value) => controller.setAutoReconnect(value)
              : null,
        ),
        if (controller.hasRememberedBle) ...[
          Text(
            'Last BMS: $remembered  •  ${controller.rememberedDeviceId}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!controller.isConnected &&
                  controller.connectionMode == BmsLinkMode.ble)
                FilledButton(
                  onPressed: controller.connecting
                      ? null
                      : controller.connectRemembered,
                  child: Text(
                    controller.reconnectPaused ? 'Connect' : 'Reconnect now',
                  ),
                ),
              if (controller.isConnected && onOpenRealtime != null)
                FilledButton(
                  onPressed: onOpenRealtime,
                  child: const Text('Open Real-Time'),
                ),
              OutlinedButton(
                onPressed: controller.forgetBms,
                child: const Text('Forget BMS'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> showBatteryOptimizationPrompt(
  BuildContext context,
  BmsController controller,
) async {
  if (!controller.pendingBatteryOptimizationPrompt) return;
  controller.pendingBatteryOptimizationPrompt = false;
  final allow = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Keep BMS monitoring alive'),
        content: const Text(
          'Disable battery optimization for PH B Pack so Bluetooth reconnect and the home-screen widget can keep working while the app is in the background.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Allow'),
          ),
        ],
      );
    },
  );
  if (allow == true) {
    await controller.acceptBatteryOptimizationPrompt();
  } else {
    await controller.dismissBatteryOptimizationPrompt();
  }
}
