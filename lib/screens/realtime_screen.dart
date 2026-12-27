import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/basic_info.dart';
import '../models/battery_chemistry.dart';
import '../models/bms_parameters.dart';
import '../models/cell_voltages.dart';
import '../models/discharge_ah_test.dart';
import '../services/bms_controller.dart';
import '../services/plan_controller.dart';
import '../theme/ph_colors.dart';
import '../theme/ph_theme.dart';
import '../widgets/cell_battery_icon.dart';
import '../widgets/upgrade_pro.dart';

class RealtimeScreen extends StatelessWidget {
  const RealtimeScreen({
    super.key,
    required this.controller,
    required this.planController,
  });

  final BmsController controller;
  final PlanController planController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: planController,
      builder: (context, _) {
        final info = controller.basicInfo!;
        final cells = controller.visibleCells;
        final params = controller.parameters;
        final alerts = _alerts(info, cells, params);
        final isPro = planController.isPro;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            _HeroSummaryCard(controller: controller, info: info),
            const SizedBox(height: 12),
            if (isPro) ...[
              _MosControlsCard(controller: controller, info: info),
              const SizedBox(height: 12),
              if (controller.ahTest.enabled) ...[
                _DischargeAhCard(controller: controller, info: info),
                const SizedBox(height: 12),
              ],
              _CellVoltagesCard(
                cells: cells,
                cellCount: controller.cellCount,
                info: info,
                chemistry: controller.selectedChemistry,
              ),
              const SizedBox(height: 12),
              _TempsAndAlertsCard(info: info, alerts: alerts),
            ] else
              UpgradeProCard(planController: planController),
          ],
        );
      },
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
        ? PhColors.emerald
        : info.isDischarging
        ? PhColors.amber
        : PhColors.muted;
    final power = info.packVoltageV * info.currentA;
    final gaugeColor = info.socPercent <= 15
        ? PhColors.coral
        : info.isCharging
        ? PhColors.emerald
        : PhColors.cyan;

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
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.35),
                    ),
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
            const SizedBox(height: 8),
            SizedBox(
              width: 188,
              height: 188,
              child: CustomPaint(
                painter: _SocGaugePainter(
                  progress: (info.socPercent.clamp(0, 100)) / 100,
                  color: gaugeColor,
                  track: Theme.of(context).colorScheme.outline,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${info.socPercent}%',
                        style: phTabular(
                          Theme.of(context).textTheme.displaySmall,
                        ).copyWith(fontWeight: FontWeight.w800, height: 1),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'SOC',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Text(
              _eta(info),
              style: phTabular(Theme.of(context).textTheme.bodyMedium),
            ),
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

class _SocGaugePainter extends CustomPainter {
  const _SocGaugePainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 10;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final valuePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 0.4);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      trackPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep * progress.clamp(0, 1),
      false,
      valuePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _SocGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.track != track;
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
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: phTabular(
              Theme.of(context).textTheme.titleMedium,
            ).copyWith(fontWeight: FontWeight.w700),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MOSFET Controls',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MosPill(
                    label: 'CHG',
                    semanticsLabel: 'Charge MOSFET',
                    enabled: info.chargeMosOn,
                    busy: controller.savingToBms,
                    onChanged: (value) => _confirmMos(
                      context,
                      chargeOn: value,
                      dischargeOn: info.dischargeMosOn,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MosPill(
                    label: 'DSG',
                    semanticsLabel: 'Discharge MOSFET',
                    enabled: info.dischargeMosOn,
                    busy: controller.savingToBms,
                    onChanged: (value) => _confirmMos(
                      context,
                      chargeOn: info.chargeMosOn,
                      dischargeOn: value,
                    ),
                  ),
                ),
              ],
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

class _MosPill extends StatelessWidget {
  const _MosPill({
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.busy,
    required this.onChanged,
  });

  final String label;
  final String semanticsLabel;
  final bool enabled;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dot = enabled ? PhColors.emerald : PhColors.coral;
    return Semantics(
      container: true,
      label: semanticsLabel,
      toggled: enabled,
      child: Container(
        height: 40,
        padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
            Transform.scale(
              scale: 0.78,
              child: Switch(
                value: enabled,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: busy ? null : onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DischargeAhCard extends StatelessWidget {
  const _DischargeAhCard({required this.controller, required this.info});

  final BmsController controller;
  final BasicInfo info;

  @override
  Widget build(BuildContext context) {
    final test = controller.ahTest.snapshot;
    final running = test.status == DischargeAhStatus.running;
    final paused = test.status == DischargeAhStatus.paused;
    final startV = test.startVoltageV ?? info.packVoltageV;
    final nowV = test.currentVoltageV ?? info.packVoltageV;
    final dischargeA = info.currentA < -0.05 ? info.currentA.abs() : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Discharge Ah Calculator',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              paused
                  ? 'Paused. Resume to keep coulomb-counting discharge current.'
                  : 'Counts amp-hours while the pack is discharging.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Text(
              test.capacityLabel,
              style: phTabular(
                Theme.of(context).textTheme.headlineMedium,
              ).copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _AhMetric(
                  label: 'Live Discharge Current',
                  value: '${dischargeA.toStringAsFixed(2)} A',
                ),
                _AhMetric(label: 'Elapsed Time', value: test.elapsedLabel),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _AhMetric(
                  label: 'Start Voltage',
                  value: '${startV.toStringAsFixed(2)} V',
                ),
                _AhMetric(
                  label: 'Current Voltage',
                  value: '${nowV.toStringAsFixed(2)} V',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (running)
                  FilledButton.tonal(
                    key: const Key('ah_test_pause'),
                    onPressed: () => controller.ahTest.pause(),
                    child: const Text('Pause'),
                  )
                else
                  FilledButton(
                    key: const Key('ah_test_resume'),
                    onPressed: controller.ahTest.resume,
                    child: const Text('Resume'),
                  ),
                OutlinedButton(
                  key: const Key('ah_test_reset'),
                  onPressed: () => controller.ahTest.reset(info: info),
                  child: const Text('Reset'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AhMetric extends StatelessWidget {
  const _AhMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: phTabular(
              Theme.of(context).textTheme.titleSmall,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CellVoltagesCard extends StatelessWidget {
  const _CellVoltagesCard({
    required this.cells,
    required this.cellCount,
    required this.info,
    required this.chemistry,
  });

  final CellVoltages? cells;
  final int cellCount;
  final BasicInfo info;
  final BatteryChemistry chemistry;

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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Cell Voltages',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: PhColors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: PhColors.amber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Δ $delta mV',
                    style: phTabular(
                      const TextStyle(
                        color: PhColors.amber,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _SummaryChip(label: 'Max Cell', value: '$maxMv mV'),
                _SummaryChip(label: 'Min Cell', value: '$minMv mV'),
                _SummaryChip(label: 'Cell Delta', value: '$delta mV'),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: count,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 0.72,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (context, index) {
                final mv = index < visible.length ? visible[index] : 0;
                final fill = mv <= 0 ? 0.0 : chemistry.fillForMillivolts(mv);
                final color = cellFillColor(fill);
                final balancing = info.isBalancing(index);
                return Container(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'C${index + 1}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          if (balancing)
                            Icon(Icons.balance, size: 12, color: color),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: CellBatteryIcon(fill: fill, color: color),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        mv <= 0 ? '--' : '${(mv / 1000).toStringAsFixed(3)}V',
                        style: phTabular(
                          TextStyle(
                            color: color,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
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
          Text(
            value,
            style: phTabular(const TextStyle(fontWeight: FontWeight.w700)),
          ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                      style: phTabular(null),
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
                color: (normal ? PhColors.emerald : PhColors.coral).withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (normal ? PhColors.emerald : PhColors.coral)
                      .withValues(alpha: 0.28),
                ),
              ),
              child: Text(
                normal ? 'Normal' : alerts.join('  •  '),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: normal ? PhColors.emerald : PhColors.coral,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
