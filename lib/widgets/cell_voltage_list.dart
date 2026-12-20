import 'package:flutter/material.dart';

import '../models/basic_info.dart';
import '../models/cell_voltages.dart';

class CellVoltageList extends StatelessWidget {
  const CellVoltageList({
    super.key,
    required this.voltages,
    required this.basicInfo,
  });

  final CellVoltages? voltages;
  final BasicInfo basicInfo;

  @override
  Widget build(BuildContext context) {
    final cells = voltages;
    if (cells == null || cells.cellCount == 0) {
      return const Card(
        child: ListTile(title: Text('Waiting for cell voltage frame 0x04')),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Min ${cells.minMv} mV   Max ${cells.maxMv} mV   '
              'Δ ${cells.deltaMv} mV   Avg ${cells.averageV.toStringAsFixed(3)} V',
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < cells.cellCount; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(width: 56, child: Text('Cell ${i + 1}')),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: ((cells.millivolts[i] - 2500) / 1700).clamp(
                          0,
                          1,
                        ),
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: Text(
                        '${cells.voltageAt(i).toStringAsFixed(3)} V',
                        textAlign: TextAlign.right,
                      ),
                    ),
                    if (basicInfo.isBalancing(i))
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(Icons.balance, size: 16),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
