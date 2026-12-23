import 'package:flutter/material.dart';

import '../models/basic_info.dart';
import '../models/bms_parameters.dart';
import '../models/cell_voltages.dart';
import '../services/bms_controller.dart';

class RealtimeScreen extends StatelessWidget {
  const RealtimeScreen({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    final info = controller.basicInfo!;
    final cells = controller.visibleCells;
    final params = controller.parameters;
    final alerts = _alerts(info, cells, params);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _HeaderCard(controller: controller, info: info),
        const SizedBox(height: 10),
        _ChargeBar(info: info),
        const SizedBox(height: 10),
        _MetricsGrid(info: info, cells: cells),
        const SizedBox(height: 10),
        _AlertsBox(alerts: alerts),
        const SizedBox(height: 10),
        _TemperatureRow(info: info),
        const SizedBox(height: 10),
        _CellGrid(cells: cells, cellCount: controller.cellCount),
      ],
    );
  }

  List<String> _alerts(
    BasicInfo info,
    CellVoltages? cells,
    BmsParameters? params,
  ) {
    final alerts = <String>[];
    if (info.socPercent <= 15) alerts.add('Low battery');
    if (info.protection.cellOverVoltage || info.protection.packOverVoltage) {
      alerts.add('Over-voltage');
    }
    if (info.protection.cellUnderVoltage || info.protection.packUnderVoltage) {
      alerts.add('Under-voltage');
    }
    if (info.protection.chargeOverCurrent ||
        info.protection.dischargeOverCurrent) {
      alerts.add('Over-current');
    }
    if (info.protection.shortCircuit) alerts.add('Short circuit');

    final temps = _namedTemps(info);
    final high = params?.dischargeOverTempC ?? 70;
    final low = params?.dischargeUnderTempC ?? -20;
    temps.forEach((name, value) {
      if (value == null) return;
      if (value >= high) alerts.add('High temperature $name');
      if (value <= low) alerts.add('Low temperature $name');
    });
    if (info.protection.chargeOverTemp || info.protection.dischargeOverTemp) {
      if (!alerts.any((item) => item.startsWith('High temperature'))) {
        alerts.add('High temperature');
      }
    }
    if (info.protection.chargeUnderTemp || info.protection.dischargeUnderTemp) {
      if (!alerts.any((item) => item.startsWith('Low temperature'))) {
        alerts.add('Low temperature');
      }
    }
    return alerts;
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.controller, required this.info});

  final BmsController controller;
  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    final balancing = info.balanceBits != 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.deviceName ?? 'PH B Pack',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(controller.macAddress ?? '--'),
                      Text('Model ${controller.modelId}'),
                    ],
                  ),
                ),
                SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: info.socPercent / 100,
                        strokeWidth: 8,
                      ),
                      Center(
                        child: Text(
                          '${info.socPercent}%',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Chip(
                  label: 'BattType',
                  value: controller.selectedChemistry.shortLabel,
                ),
                _Chip(label: 'Cells', value: '${controller.cellCount}S'),
                _Chip(
                  label: 'BattSwitch',
                  value: info.dischargeMosOn ? 'ON' : 'OFF',
                ),
                const _Chip(label: 'HeatState', value: 'OFF'),
                _Chip(label: 'BalState', value: balancing ? 'ON' : 'OFF'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChargeBar extends StatelessWidget {
  const _ChargeBar({required this.info});

  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    final state = info.isCharging
        ? 'Charging'
        : info.isDischarging
        ? 'Discharging'
        : 'Idle';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(state, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(_estimate(info)),
            const SizedBox(height: 8),
            Text(
              'ChgMos ${info.chargeMosOn ? 'ON' : 'OFF'}   '
              'DisMos ${info.dischargeMosOn ? 'ON' : 'OFF'}',
            ),
          ],
        ),
      ),
    );
  }

  String _estimate(BasicInfo info) {
    if (info.isCharging && info.currentA > 0.05) {
      final remain = (info.nominalCapacityAh - info.residualCapacityAh).clamp(
        0,
        info.nominalCapacityAh,
      );
      return 'Charge time ${_formatHours(remain / info.currentA)}';
    }
    if (info.isDischarging && info.currentA < -0.05) {
      return 'Discharge time ${_formatHours(info.residualCapacityAh / info.currentA.abs())}';
    }
    return 'Estimated time --';
  }

  String _formatHours(double hours) {
    if (!hours.isFinite || hours < 0) return '--';
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h <= 0) return '${m}m';
    return '${h}h ${m}m';
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.info, required this.cells});

  final BasicInfo info;
  final CellVoltages? cells;

  @override
  Widget build(BuildContext context) {
    final high = cells == null ? 0.0 : cells!.maxMv / 1000.0;
    final low = cells == null ? 0.0 : cells!.minMv / 1000.0;
    final ave = cells?.averageV ?? 0.0;
    final diff = cells == null ? 0.0 : cells!.deltaMv / 1000.0;
    final items = [
      ('Total Volt', '${info.packVoltageV.toStringAsFixed(2)} V'),
      ('Current', '${info.currentA.toStringAsFixed(2)} A'),
      ('Power', '${(info.packVoltageV * info.currentA).toStringAsFixed(1)} W'),
      ('Cycles', '${info.cycles}'),
      ('High Volt', '${high.toStringAsFixed(3)} V'),
      ('Low Volt', '${low.toStringAsFixed(3)} V'),
      ('Ave Volt', '${ave.toStringAsFixed(3)} V'),
      ('Diff Volt', '${diff.toStringAsFixed(3)} V'),
    ];

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 0.92,
      crossAxisSpacing: 6,
      mainAxisSpacing: 6,
      children: [
        for (final item in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.$1,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.$2,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AlertsBox extends StatelessWidget {
  const _AlertsBox({required this.alerts});

  final List<String> alerts;

  @override
  Widget build(BuildContext context) {
    final normal = alerts.isEmpty;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      color: normal
          ? (dark ? const Color(0xFF14301F) : const Color(0xFFD9F5E3))
          : (dark ? const Color(0xFF3A1515) : const Color(0xFFF8D6D6)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Alerts / Security',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              normal ? 'Normal' : alerts.join('  •  '),
              style: TextStyle(
                color: normal
                    ? (dark ? const Color(0xFF5DDB8A) : const Color(0xFF1B7A3A))
                    : (dark
                          ? const Color(0xFFFF6B6B)
                          : const Color(0xFFB42318)),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemperatureRow extends StatelessWidget {
  const _TemperatureRow({required this.info});

  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    final temps = _namedTemps(info);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            for (final entry in temps.entries)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      entry.key,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text(
                      entry.value == null
                          ? '--'
                          : '${entry.value!.toStringAsFixed(1)} °C',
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

class _CellGrid extends StatelessWidget {
  const _CellGrid({required this.cells, required this.cellCount});

  final CellVoltages? cells;
  final int cellCount;

  @override
  Widget build(BuildContext context) {
    final values = cells?.millivolts ?? const <int>[];
    final count = cellCount > 0 ? cellCount : values.length;
    if (count == 0) {
      return const Card(
        child: ListTile(title: Text('Waiting for cell voltages')),
      );
    }
    final visible = values.take(count).toList();
    final maxMv = visible.isEmpty ? 0 : visible.reduce((a, b) => a > b ? a : b);
    final minMv = visible.isEmpty ? 0 : visible.reduce((a, b) => a < b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cells', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: count,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 0.78,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemBuilder: (context, index) {
                final mv = index < visible.length ? visible[index] : 0;
                final isHigh = visible.isNotEmpty && mv == maxMv;
                final isLow =
                    visible.isNotEmpty && mv == minMv && maxMv != minMv;
                final fill = ((mv - 2500) / 1700).clamp(0.0, 1.0);
                final color = isHigh
                    ? const Color(0xFFFFB020)
                    : isLow
                    ? const Color(0xFFFF6B6B)
                    : Theme.of(context).colorScheme.primary;
                return Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.7)),
                  ),
                  child: Column(
                    children: [
                      Text('${index + 1}'),
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: fill == 0 ? 0.04 : fill,
                            widthFactor: 0.28,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        mv == 0 ? '--' : (mv / 1000).toStringAsFixed(3),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1A2228)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$label  $value'),
    );
  }
}

Map<String, double?> _namedTemps(BasicInfo info) {
  final temps = info.temperaturesC;
  return {
    'MOS': temps.isNotEmpty ? temps[0] : null,
    'T1': temps.length > 1 ? temps[1] : (temps.isNotEmpty ? temps[0] : null),
    'T2': temps.length > 2 ? temps[2] : (temps.length > 1 ? temps[1] : null),
  };
}
