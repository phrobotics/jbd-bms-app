import 'package:flutter/material.dart';

import '../models/connection_mode.dart';
import '../protocol/jbd_constants.dart';
import '../services/bms_controller.dart';

class InformationScreen extends StatelessWidget {
  const InformationScreen({
    super.key,
    required this.controller,
    this.embedded = false,
  });

  final BmsController controller;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final info = controller.basicInfo;
    final rows = <(String, String)>[
      ('Device name', controller.deviceName ?? '--'),
      ('MAC address', controller.macAddress ?? '--'),
      ('Model ID', controller.modelId),
      ('Hardware version', controller.hardwareVersion ?? '--'),
      ('Firmware version', info?.softwareVersion ?? '--'),
      (
        'Manufacture date',
        info?.manufactureDate?.toIso8601String().split('T').first ?? '--',
      ),
      ('Cell count', '${controller.cellCount}S'),
      ('Chemistry', controller.selectedChemistry.label),
      ('UART', '${JbdConstants.uartBaudRate} bps 8N1'),
      ('BLE service', 'FF00'),
      ('Notify / Write', 'FF01 / FF02'),
      ('Connection', controller.linkStatus.label),
      ('Transport', controller.connectionMode.label),
    ];

    final card = Card(
      child: Column(
        children: [
          const ListTile(title: Text('Device Information')),
          for (final row in rows)
            ListTile(
              dense: true,
              title: Text(row.$1),
              trailing: SizedBox(
                width: 180,
                child: Text(row.$2, textAlign: TextAlign.right),
              ),
            ),
        ],
      ),
    );
    if (embedded) return card;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [card],
    );
  }
}
