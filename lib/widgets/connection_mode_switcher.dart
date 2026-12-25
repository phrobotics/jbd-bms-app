import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../services/bms_controller.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<BmsLinkMode>(
                segments: const [
                  ButtonSegment(
                    value: BmsLinkMode.ble,
                    label: Text('Bluetooth (BLE)'),
                    icon: Icon(Icons.bluetooth),
                  ),
                  ButtonSegment(
                    value: BmsLinkMode.usb,
                    label: Text('USB (OTG)'),
                    icon: Icon(Icons.usb),
                  ),
                ],
                showSelectedIcon: false,
                selected: {controller.connectionMode},
                onSelectionChanged: controller.connecting
                    ? null
                    : (value) => controller.setConnectionMode(value.first),
              ),
            ),
          ],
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
