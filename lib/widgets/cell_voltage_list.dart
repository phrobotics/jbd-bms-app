import 'package:flutter/material.dart';

import '../models/basic_info.dart';
import '../models/battery_chemistry.dart';
import '../models/cell_voltages.dart';
import '../theme/ph_theme.dart';
import 'cell_battery_icon.dart';

class CellVoltageList extends StatelessWidget {
  const CellVoltageList({
    super.key,
    required this.voltages,
    required this.basicInfo,
    required this.chemistry,
  });

  final CellVoltages? voltages;
  final BasicInfo basicInfo;
  final BatteryChemistry chemistry;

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
                    SizedBox(width: 36, child: Text('C${i + 1}')),
                    CellBatteryIcon(
                      fill: chemistry.fillForMillivolts(cells.millivolts[i]),
                      color: cellFillColor(
                        chemistry.fillForMillivolts(cells.millivolts[i]),
                      ),
                      width: 16,
                      height: 28,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: chemistry.fillForMillivolts(
                            cells.millivolts[i],
                          ),
                          minHeight: 8,
                          color: cellFillColor(
                            chemistry.fillForMillivolts(cells.millivolts[i]),
                          ),
                          backgroundColor: cellFillColor(
                            chemistry.fillForMillivolts(cells.millivolts[i]),
                          ).withValues(alpha: 0.16),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: Text(
                        '${cells.voltageAt(i).toStringAsFixed(3)}V',
                        textAlign: TextAlign.right,
                        style: phTabular(null),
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
