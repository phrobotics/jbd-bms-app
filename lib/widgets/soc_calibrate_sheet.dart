import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../protocol/jbd_soc.dart';
import '../services/bms_controller.dart';
import '../theme/ph_colors.dart';
import '../theme/ph_theme.dart';

Future<void> showSocCalibrateSheet(
  BuildContext context,
  BmsController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SocCalibrateSheet(controller: controller),
  );
}

class SocCalibrateButton extends StatelessWidget {
  const SocCalibrateButton({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      key: const Key('soc_set_calibrate_button'),
      onPressed: controller.basicInfo == null || controller.savingToBms
          ? null
          : () => showSocCalibrateSheet(context, controller),
      icon: const Icon(Icons.battery_saver_outlined),
      label: const Text('Set / Calibrate SOC'),
    );
  }
}

class SocCalibrateSheet extends StatefulWidget {
  const SocCalibrateSheet({super.key, required this.controller});

  final BmsController controller;

  @override
  State<SocCalibrateSheet> createState() => _SocCalibrateSheetState();
}

class _SocCalibrateSheetState extends State<SocCalibrateSheet> {
  late int _targetSoc;
  late final TextEditingController _socField;
  bool _busy = false;
  String? _result;

  BmsController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _targetSoc = controller.basicInfo?.socPercent.clamp(0, 100) ?? 100;
    _socField = TextEditingController(text: '$_targetSoc');
    controller.addListener(_onController);
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    _socField.dispose();
    super.dispose();
  }

  void _onController() {
    if (mounted) setState(() {});
  }

  double get _nominalAh {
    final info = controller.basicInfo;
    if (info != null && info.nominalCapacityAh > 0) {
      return info.nominalCapacityAh;
    }
    return controller.parameters?.designCapacityAh ?? 0;
  }

  int get _remainingRaw => JbdSocCodec.remainingRawFromSoc(
    socPercent: _targetSoc,
    nominalAh: _nominalAh,
  );

  void _setTarget(int value) {
    final soc = value.clamp(0, 100);
    setState(() {
      _targetSoc = soc;
      if (_socField.text != '$soc') {
        _socField.text = '$soc';
        _socField.selection = TextSelection.collapsed(offset: '$soc'.length);
      }
    });
  }

  Future<void> _apply({required bool syncFull}) async {
    if (syncFull) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Calibrate / Sync 100%'),
          content: const Text(
            'Charge the battery fully before syncing SOC to 100%. '
            'This writes remaining capacity equal to the pack nominal capacity.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Sync 100%'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _busy = true;
      _result = null;
    });
    final ok = syncFull
        ? await controller.calibrateSocToFull()
        : await controller.setSocPercent(_targetSoc);
    if (!mounted) return;
    final info = controller.basicInfo;
    setState(() {
      _busy = false;
      _result = ok
          ? (controller.successMessage ??
                'BMS reports ${info?.socPercent ?? '--'}% / '
                    '${info?.residualCapacityAh.toStringAsFixed(2) ?? '--'} Ah.')
          : (controller.lastError ?? JbdSocCodec.unsupportedWriteMessage);
      if (ok && info != null) {
        _setTarget(info.socPercent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = controller.basicInfo;
    final cells = controller.visibleCells;
    final avgCell = cells == null || cells.millivolts.isEmpty
        ? null
        : cells.averageV;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SOC Set / Calibrate',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Writes remaining capacity to the BMS, then re-reads RSOC from basic info.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _MetricRow(
                      label: 'Current RSOC',
                      value: '${info?.socPercent ?? '--'}%',
                    ),
                    _MetricRow(
                      label: 'Remaining capacity',
                      value: info == null
                          ? '--'
                          : '${info.residualCapacityAh.toStringAsFixed(2)} Ah',
                    ),
                    _MetricRow(
                      label: 'Nominal / rated capacity',
                      value: _nominalAh <= 0
                          ? '--'
                          : '${_nominalAh.toStringAsFixed(2)} Ah',
                    ),
                    _MetricRow(
                      label: 'Pack voltage',
                      value: info == null
                          ? '--'
                          : '${info.packVoltageV.toStringAsFixed(2)} V',
                    ),
                    _MetricRow(
                      label: 'Average cell voltage',
                      value: avgCell == null
                          ? '--'
                          : '${avgCell.toStringAsFixed(3)} V',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Target SOC', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              '$_targetSoc%',
              style: phTabular(
                Theme.of(context).textTheme.headlineMedium,
              ).copyWith(fontWeight: FontWeight.w800, color: PhColors.emerald),
            ),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _targetSoc.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 100,
                    label: '$_targetSoc%',
                    onChanged: _busy
                        ? null
                        : (value) => _setTarget(value.round()),
                  ),
                ),
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: _socField,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      suffixText: '%',
                      isDense: true,
                    ),
                    onChanged: (value) {
                      final parsed = int.tryParse(value);
                      if (parsed != null) _setTarget(parsed);
                    },
                  ),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PhColors.emerald.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: PhColors.emerald.withValues(alpha: 0.28),
                ),
              ),
              child: Text(
                'Live write preview: '
                '${JbdSocCodec.rawToAh(_remainingRaw).toStringAsFixed(2)} Ah  •  '
                '${JbdSocCodec.rawToMah(_remainingRaw)} mAh  •  '
                '$_remainingRaw × 10 mAh',
                style: phTabular(
                  Theme.of(context).textTheme.bodyMedium,
                ).copyWith(color: PhColors.emerald),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy || controller.savingToBms
                  ? null
                  : () => _apply(syncFull: false),
              child: Text(_busy ? 'Writing...' : 'Set SOC to $_targetSoc%'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy || controller.savingToBms
                  ? null
                  : () => _apply(syncFull: true),
              child: const Text('Sync 100% Full'),
            ),
            const SizedBox(height: 8),
            Text(
              'Charge the battery fully before using Calibrate / Sync 100%.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_result != null) ...[
              const SizedBox(height: 12),
              Text(
                _result!,
                style: TextStyle(
                  color: controller.lastError == null
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            if (controller.transport.lastTxHex.isNotEmpty ||
                controller.transport.lastRxHex.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'TX ${controller.transport.lastTxHex.isEmpty ? '--' : controller.transport.lastTxHex}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                'RX ${controller.transport.lastRxHex.isEmpty ? '--' : controller.transport.lastRxHex}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: phTabular(const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
