import 'package:flutter/material.dart';

import '../protocol/jbd_password.dart';
import '../services/bms_controller.dart';

class ClearBmsPasswordButton extends StatelessWidget {
  const ClearBmsPasswordButton({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    final ready = controller.usbPasswordClearReady && !controller.savingToBms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const Key('clear_bms_password_button'),
          onPressed: ready ? () => _confirmAndClear(context) : null,
          icon: controller.clearingPassword
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_reset),
          label: Text(
            controller.clearingPassword
                ? 'Clearing password...'
                : 'Clear BMS Password',
          ),
        ),
        if (!controller.usbPasswordClearReady) ...[
          const SizedBox(height: 6),
          Text(
            JbdPassword.usbClearRequired,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Future<void> _confirmAndClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear BMS Password'),
        content: const Text(
          'This will attempt to clear the BMS password over USB-UART',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear Password'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await controller.clearBmsPasswordOverUsb();
    if (!context.mounted) return;
    final tx = controller.transport.lastTxHex;
    final rx = controller.transport.lastRxHex;
    final detail = [
      if (tx.isNotEmpty) 'TX $tx',
      if (rx.isNotEmpty) 'RX $rx',
    ].join('  ');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '${controller.successMessage ?? 'BMS password cleared.'}'
                    '${detail.isEmpty ? '' : '\n$detail'}'
              : (controller.lastError ?? JbdPassword.usbClearUnsupported),
        ),
      ),
    );
  }
}
