import 'package:flutter/material.dart';

import '../services/bms_controller.dart';

class UartAlertBanner extends StatelessWidget {
  const UartAlertBanner({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.uartDirectConnectRequired ||
        controller.uartBannerDismissed) {
      return const SizedBox.shrink();
    }

    return Material(
      color: Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(
              Icons.usb,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '0x84: Rejected. Switch to USB-OTG.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: controller.connecting
                  ? null
                  : () => controller.switchToUsbOtg(),
              child: const Text('Switch to USB-OTG'),
            ),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: controller.dismissUartBanner,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
