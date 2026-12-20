import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/battery_chemistry.dart';
import '../models/bms_parameters.dart';
import '../protocol/uart_debug_entry.dart';
import '../services/bms_controller.dart';

class ParametersScreen extends StatefulWidget {
  const ParametersScreen({super.key, required this.controller});

  final BmsController controller;

  @override
  State<ParametersScreen> createState() => _ParametersScreenState();
}

class _ParametersScreenState extends State<ParametersScreen> {
  BmsController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final params = controller.draftParameters ?? controller.parameters;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            if (controller.lastError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  controller.lastError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (controller.successMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  controller.successMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            if (controller.savingToBms)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text('Writing to BMS...'),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        controller.loadingParameters || controller.savingToBms
                        ? null
                        : controller.readParameters,
                    icon: const Icon(Icons.download),
                    label: const Text('UART Read'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed:
                        controller.savingToBms ||
                            controller.loadingParameters ||
                            params == null
                        ? null
                        : () => _confirmWrite(context),
                    icon: const Icon(Icons.upload),
                    label: const Text('UART Write'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ChemistryCard(
              controller: controller,
              onChanged: (chemistry) => _confirmChemistry(context, chemistry),
            ),
            const SizedBox(height: 12),
            _CellCountCard(
              controller: controller,
              onChanged: (count) => _confirmCellCount(context, count),
            ),
            const SizedBox(height: 12),
            if (controller.loadingParameters)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (params == null)
              const Card(
                child: ListTile(
                  title: Text('Parameters unavailable'),
                  subtitle: Text(
                    'Tap UART Read to load settings from the BMS.',
                  ),
                ),
              )
            else
              _EditableParameters(
                parameters: params,
                onChanged: controller.updateDraft,
              ),
            const SizedBox(height: 16),
            _FactoryResetCard(controller: controller),
            const SizedBox(height: 12),
            _UartDebugLog(entries: controller.uartDebugLog),
          ],
        );
      },
    );
  }

  Future<void> _confirmChemistry(
    BuildContext context,
    BatteryChemistry chemistry,
  ) async {
    if (chemistry == controller.selectedChemistry) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Apply ${chemistry.shortLabel} defaults?'),
          content: Text(
            'This loads the ${chemistry.label} voltage limits and pack protections '
            'for the current cell count, then writes them to the BMS.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Write to BMS'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    final ok = await controller.writeChemistryProfile(chemistry);
    if (!context.mounted) return;
    _toast(
      context,
      ok
          ? '${chemistry.shortLabel} defaults written and re-read from the BMS.'
          : (controller.lastError ?? 'Chemistry write failed'),
    );
  }

  Future<void> _confirmCellCount(BuildContext context, int count) async {
    if (count == controller.cellCount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Set cell count to ${count}S?'),
          content: Text(
            'This writes the ${count}S cell-count setting over UART and '
            'recalculates pack voltage protections.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Write cell count'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    final ok = await controller.writeCellCount(count);
    if (!context.mounted) return;
    _toast(
      context,
      ok
          ? 'Cell count confirmed as ${controller.cellCount}S.'
          : (controller.lastError ?? 'Cell count write failed'),
    );
  }

  Future<void> _confirmWrite(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Write parameters to BMS?'),
          content: const Text(
            'The edited protection values will be written over UART V4, then re-read.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('UART Write'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    final ok = await controller.writeDraftParameters();
    if (!context.mounted) return;
    _toast(
      context,
      ok
          ? 'Parameters written and re-read from the BMS.'
          : (controller.lastError ?? 'Parameter write failed'),
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ChemistryCard extends StatelessWidget {
  const _ChemistryCard({required this.controller, required this.onChanged});

  final BmsController controller;
  final ValueChanged<BatteryChemistry> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Battery Type',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text('LFP uses 3.65V cell OV. NMC uses 4.20V cell OV.'),
            const SizedBox(height: 12),
            SegmentedButton<BatteryChemistry>(
              segments: [
                for (final chemistry in BatteryChemistry.values)
                  ButtonSegment(
                    value: chemistry,
                    label: Text(chemistry.shortLabel),
                  ),
              ],
              selected: {controller.selectedChemistry},
              onSelectionChanged: controller.savingToBms
                  ? null
                  : (value) => onChanged(value.first),
            ),
          ],
        ),
      ),
    );
  }
}

class _CellCountCard extends StatelessWidget {
  const _CellCountCard({required this.controller, required this.onChanged});

  final BmsController controller;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = controller.cellCount.clamp(4, 24);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cell Count (4S–24S)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: ValueKey(current),
              initialValue: current,
              items: [
                for (var count = 4; count <= 24; count++)
                  DropdownMenuItem(value: count, child: Text('${count}S')),
              ],
              onChanged: controller.savingToBms
                  ? null
                  : (value) {
                      if (value != null) onChanged(value);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableParameters extends StatelessWidget {
  const _EditableParameters({
    required this.parameters,
    required this.onChanged,
  });

  final BmsParameters parameters;
  final ValueChanged<BmsParameters> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _NumberField(
              label: 'Design capacity (Ah)',
              value: parameters.designCapacityAh,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(designCapacityAh: value)),
            ),
            _NumberField(
              label: 'Cell OV (mV)',
              value: parameters.cellOverVoltageMv.toDouble(),
              integer: true,
              onSubmitted: (value) => onChanged(
                parameters.copyWith(cellOverVoltageMv: value.round()),
              ),
            ),
            _NumberField(
              label: 'Cell OV release (mV)',
              value: parameters.cellOverVoltageReleaseMv.toDouble(),
              integer: true,
              onSubmitted: (value) => onChanged(
                parameters.copyWith(cellOverVoltageReleaseMv: value.round()),
              ),
            ),
            _NumberField(
              label: 'Cell UV (mV)',
              value: parameters.cellUnderVoltageMv.toDouble(),
              integer: true,
              onSubmitted: (value) => onChanged(
                parameters.copyWith(cellUnderVoltageMv: value.round()),
              ),
            ),
            _NumberField(
              label: 'Cell UV release (mV)',
              value: parameters.cellUnderVoltageReleaseMv.toDouble(),
              integer: true,
              onSubmitted: (value) => onChanged(
                parameters.copyWith(cellUnderVoltageReleaseMv: value.round()),
              ),
            ),
            _NumberField(
              label: 'Pack OV (V)',
              value: parameters.packOverVoltageV,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(packOverVoltageV: value)),
            ),
            _NumberField(
              label: 'Pack UV (V)',
              value: parameters.packUnderVoltageV,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(packUnderVoltageV: value)),
            ),
            _NumberField(
              label: 'Balance start (mV)',
              value: parameters.balanceStartMv.toDouble(),
              integer: true,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(balanceStartMv: value.round())),
            ),
            _NumberField(
              label: 'Balance window (mV)',
              value: parameters.balanceWindowMv.toDouble(),
              integer: true,
              onSubmitted: (value) => onChanged(
                parameters.copyWith(balanceWindowMv: value.round()),
              ),
            ),
            _NumberField(
              label: 'Charge OT (°C)',
              value: parameters.chargeOverTempC,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(chargeOverTempC: value)),
            ),
            _NumberField(
              label: 'Discharge OT (°C)',
              value: parameters.dischargeOverTempC,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(dischargeOverTempC: value)),
            ),
            _NumberField(
              label: 'Charge OC (A)',
              value: parameters.chargeOverCurrentA,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(chargeOverCurrentA: value)),
            ),
            _NumberField(
              label: 'Discharge OC (A)',
              value: parameters.dischargeOverCurrentA,
              onSubmitted: (value) =>
                  onChanged(parameters.copyWith(dischargeOverCurrentA: value)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onSubmitted,
    this.integer = false,
  });

  final String label;
  final double value;
  final ValueChanged<double> onSubmitted;
  final bool integer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        key: ValueKey('$label-$value'),
        initialValue: integer
            ? value.round().toString()
            : value.toStringAsFixed(2),
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[-0-9.]')),
        ],
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        onFieldSubmitted: (text) {
          final parsed = double.tryParse(text);
          if (parsed != null) onSubmitted(parsed);
        },
      ),
    );
  }
}

class _FactoryResetCard extends StatelessWidget {
  const _FactoryResetCard({required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC62828),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF7F1D1D),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: controller.savingToBms || controller.parameters == null
                  ? null
                  : () => _confirmFactoryReset(context),
              child: Text(
                controller.resetting
                    ? 'Restoring defaults...'
                    : 'Factory Reset (Restore Defaults)',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Resets all modified BMS settings back to original company default values.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmFactoryReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Factory Reset BMS?'),
          content: const Text(
            'This will erase all custom/modified parameters and restore the BMS to its original factory default settings. Do you want to continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC62828),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reset to Factory Default'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await controller.factoryReset();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'BMS restored to factory defaults.'
              : (controller.lastError ?? 'Factory reset failed'),
        ),
      ),
    );
  }
}

class _UartDebugLog extends StatelessWidget {
  const _UartDebugLog({required this.entries});

  final List<UartDebugEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        title: const Text('UART Debug Log'),
        subtitle: Text(
          entries.isEmpty
              ? 'Last TX/RX packets will appear here'
              : '${entries.length} recent UART events',
        ),
        children: [
          if (entries.isEmpty)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('No UART packets yet.'),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        entry.line,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: entry.errorStatus
                              ? Theme.of(context).colorScheme.error
                              : null,
                          fontWeight: entry.errorStatus
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
