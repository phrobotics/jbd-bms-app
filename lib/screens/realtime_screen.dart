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
        _HeroSummaryCard(controller: controller, info: info),
        const SizedBox(height: 12),
        _MosControlsCard(controller: controller, info: info),
        const SizedBox(height: 12),
        _CellVoltagesCard(cells: cells, cellCount: controller.cellCount),
        const SizedBox(height: 12),
        _TempsAndAlertsCard(info: info, alerts: alerts),
      ],
    );
  }

  List<String> _alerts(
    BasicInfo info,
    CellVoltages? cells,
    BmsParameters? params,
  ) {
    final alerts = <String>[...info.protection.activeLabels];
    if (info.socPercent <= 15) alerts.add('Low battery');
    final temps = info.temperaturesC;
    final high = params?.dischargeOverTempC ?? 70;
    final low = params?.dischargeUnderTempC ?? -20;
    for (var i = 0; i < temps.length; i++) {
      if (temps[i] >= high) alerts.add('High temperature T${i + 1}');
      if (temps[i] <= low) alerts.add('Low temperature T${i + 1}');
    }
    return alerts.toSet().toList();
  }
}

class _HeroSummaryCard extends StatelessWidget {
  const _HeroSummaryCard({required this.controller, required this.info});

  final BmsController controller;
  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    final state = info.isCharging
        ? 'Charging'
        : info.isDischarging
        ? 'Discharging'
        : 'Idle';
    final badgeColor = info.isCharging
        ? const Color(0xFF1F8A4C)
        : info.isDischarging
        ? const Color(0xFFB45309)
        : Theme.of(context).colorScheme.outline;
    final power = info.packVoltageV * info.currentA;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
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
                      Text(
                        '${controller.cellCount}S  •  ${controller.selectedChemistry.shortLabel}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    state,
                    style: TextStyle(
                      color: badgeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${info.socPercent}%',
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(height: 4),
            Text(_eta(info), style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 16),
            Row(
              children: [
                _HeroMetric(
                  label: 'Pack Voltage',
                  value: '${info.packVoltageV.toStringAsFixed(2)} V',
                ),
                _HeroMetric(
                  label: 'Current',
                  value: '${info.currentA.toStringAsFixed(2)} A',
                ),
                _HeroMetric(
                  label: 'Power',
                  value: '${power.toStringAsFixed(1)} W',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _eta(BasicInfo info) {
    if (info.isCharging && info.currentA > 0.05) {
      final remain = (info.nominalCapacityAh - info.residualCapacityAh).clamp(
        0,
        info.nominalCapacityAh,
      );
      return 'ETA ${_formatHours(remain / info.currentA)} to full';
    }
    if (info.isDischarging && info.currentA < -0.05) {
      return 'ETA ${_formatHours(info.residualCapacityAh / info.currentA.abs())} remaining';
    }
    return 'ETA --';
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

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _MosControlsCard extends StatelessWidget {
  const _MosControlsCard({required this.controller, required this.info});

  final BmsController controller;
  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Text(
                'Quick Controls',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            SwitchListTile(
              title: const Text('Charge MOSFET'),
              subtitle: Text(info.chargeMosOn ? 'On' : 'Off'),
              value: info.chargeMosOn,
              onChanged: controller.savingToBms
                  ? null
                  : (value) => _confirmMos(
                      context,
                      chargeOn: value,
                      dischargeOn: info.dischargeMosOn,
                    ),
            ),
            SwitchListTile(
              title: const Text('Discharge MOSFET'),
              subtitle: Text(info.dischargeMosOn ? 'On' : 'Off'),
              value: info.dischargeMosOn,
              onChanged: controller.savingToBms
                  ? null
                  : (value) => _confirmMos(
                      context,
                      chargeOn: info.chargeMosOn,
                      dischargeOn: value,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmMos(
    BuildContext context, {
    required bool chargeOn,
    required bool dischargeOn,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change MOSFET state?'),
        content: Text(
          'Charge MOS ${chargeOn ? 'ON' : 'OFF'}  •  '
          'Discharge MOS ${dischargeOn ? 'ON' : 'OFF'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.setMos(chargeOn: chargeOn, dischargeOn: dischargeOn);
    }
  }
}

class _CellVoltagesCard extends StatelessWidget {
  const _CellVoltagesCard({required this.cells, required this.cellCount});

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
    final delta = visible.isEmpty ? 0 : maxMv - minMv;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cell Voltages',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _SummaryChip(label: 'Max Cell', value: '$maxMv mV'),
                _SummaryChip(label: 'Min Cell', value: '$minMv mV'),
                _SummaryChip(label: 'Cell Delta', value: '$delta mV'),
              ],
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: count,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 1.55,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (context, index) {
                final mv = index < visible.length ? visible[index] : 0;
                final isHigh = visible.isNotEmpty && mv == maxMv;
                final isLow =
                    visible.isNotEmpty && mv == minMv && maxMv != minMv;
                final color = isHigh
                    ? const Color(0xFFB45309)
                    : isLow
                    ? const Color(0xFFB42318)
                    : Theme.of(context).colorScheme.primary;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Cell ${index + 1}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Text(
                        mv == 0 ? '--' : '${(mv / 1000).toStringAsFixed(3)} V',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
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

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _TempsAndAlertsCard extends StatelessWidget {
  const _TempsAndAlertsCard({required this.info, required this.alerts});

  final BasicInfo info;
  final List<String> alerts;

  @override
  Widget build(BuildContext context) {
    final normal = alerts.isEmpty;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Temperatures & Alerts',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < info.temperaturesC.length; i++)
                  Chip(
                    label: Text(
                      'T${i + 1}  ${info.temperaturesC[i].toStringAsFixed(1)} °C',
                    ),
                  ),
                if (info.temperaturesC.isEmpty)
                  const Chip(label: Text('No sensors')),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: normal
                    ? (dark ? const Color(0xFF14301F) : const Color(0xFFD9F5E3))
                    : (dark
                          ? const Color(0xFF3A1515)
                          : const Color(0xFFF8D6D6)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                normal ? 'Normal' : alerts.join('  •  '),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: normal
                      ? (dark
                            ? const Color(0xFF5DDB8A)
                            : const Color(0xFF1B7A3A))
                      : (dark
                            ? const Color(0xFFFF6B6B)
                            : const Color(0xFFB42318)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
