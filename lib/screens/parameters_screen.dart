import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/battery_chemistry.dart';
import '../models/bms_parameters.dart';
import '../models/factory_defaults.dart';
import '../protocol/jbd_constants.dart';
import '../protocol/jbd_password.dart';
import '../services/bms_controller.dart';
import '../services/plan_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/upgrade_pro.dart';
import '../widgets/soc_calibrate_sheet.dart';
import '../widgets/uart_alert_banner.dart';
import '../widgets/widget_settings_section.dart';

enum ParametersPane { settings, service }

class ParametersScreen extends StatefulWidget {
  const ParametersScreen({
    super.key,
    required this.controller,
    this.pane = ParametersPane.settings,
    this.themeController,
    this.widgetController,
    this.planController,
    this.embedded = false,
  });

  final BmsController controller;
  final ParametersPane pane;
  final ThemeController? themeController;
  final WidgetController? widgetController;
  final PlanController? planController;
  final bool embedded;

  @override
  State<ParametersScreen> createState() => _ParametersScreenState();
}

class _ParametersScreenState extends State<ParametersScreen> {
  BmsController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        controller,
        if (widget.themeController != null) widget.themeController!,
        if (widget.planController != null) widget.planController!,
      ]),
      builder: (context, _) {
        final params = controller.draftParameters ?? controller.parameters;
        final children = widget.pane == ParametersPane.service
            ? _serviceChildren(context)
            : _settingsChildren(context, params);
        if (widget.embedded) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: children,
        );
      },
    );
  }

  List<Widget> _settingsChildren(BuildContext context, BmsParameters? params) {
    final theme = widget.themeController;
    return [
      if (theme != null) ...[
        Card(
          child: SwitchListTile(
            key: const Key('dark_mode_switch'),
            title: const Text('Dark Mode'),
            subtitle: Text(
              theme.isDarkMode
                  ? 'Dark theme is on. Light Mode is off.'
                  : 'Light theme is on. Dark Mode is off.',
            ),
            secondary: Icon(
              theme.isDarkMode ? Icons.dark_mode : Icons.light_mode,
            ),
            value: theme.isDarkMode,
            onChanged: theme.setDarkMode,
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (widget.planController != null) ...[
        ProPreviewSwitch(planController: widget.planController!),
        const SizedBox(height: 12),
        if (widget.planController!.isPro) ...[
          Card(
            child: SwitchListTile(
              key: const Key('calculate_discharging_switch'),
              title: const Text('Calculate Discharging (Ah Test)'),
              subtitle: Text(
                controller.ahTest.enabled
                    ? 'Live Discharge Ah Calculator is shown on Monitor.'
                    : 'Off by default. Turn on to show the calculator on Monitor.',
              ),
              secondary: const Icon(Icons.av_timer_outlined),
              value: controller.ahTest.enabled,
              onChanged: (value) => controller.ahTest.setEnabled(
                value,
                info: controller.basicInfo,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
      if (controller.lastError != null &&
          controller.lastError != JbdPassword.usbUartFallbackPrompt)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            controller.lastError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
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
      _CapacityCard(parameters: params),
      const SizedBox(height: 12),
      _SocCalibrationCard(controller: controller),
      const SizedBox(height: 12),
      _ConnectionActionsCard(
        controller: controller,
        canWrite: params != null,
        onRead: () => _readParameters(context),
        onWrite: () => _confirmWrite(context),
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
            contentPadding: EdgeInsets.all(16),
            title: Text('Parameters unavailable'),
            subtitle: Text('Tap UART Read to load settings from the BMS.'),
          ),
        )
      else
        _EditableParameters(
          parameters: params,
          onChanged: controller.updateDraft,
        ),
      if (widget.widgetController != null) ...[
        const SizedBox(height: 12),
        WidgetSettingsSection(controller: widget.widgetController!),
      ],
    ];
  }

  List<Widget> _serviceChildren(BuildContext context) {
    return [
      UartAlertBanner(controller: controller),
      if (controller.uartDirectConnectRequired &&
          !controller.uartBannerDismissed)
        const SizedBox(height: 12),
      _UnlockFactoryCard(
        controller: controller,
        onUnlock: (password) => _unlockFactory(context, password),
        onClearPassword: () => _clearPassword(context),
      ),
      const SizedBox(height: 12),
      _FactoryResetCard(
        controller: controller,
        onFinished: (ok) =>
            _afterWrite(context, ok, retry: controller.factoryReset),
      ),
    ];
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
    var ok = await controller.writeChemistryProfile(chemistry);
    if (!context.mounted) return;
    ok = await _afterWrite(
      context,
      ok,
      retry: () => controller.writeChemistryProfile(chemistry),
    );
    if (!context.mounted) return;
    _toast(context, _resultToast(ok, '${chemistry.shortLabel} defaults saved'));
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
    var ok = await controller.writeCellCount(count);
    if (!context.mounted) return;
    ok = await _afterWrite(
      context,
      ok,
      retry: () => controller.writeCellCount(count),
    );
    if (!context.mounted) return;
    _toast(
      context,
      _resultToast(ok, 'Cell count saved as ${controller.cellCount}S'),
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
    var ok = await controller.writeDraftParameters();
    if (!context.mounted) return;
    ok = await _afterWrite(context, ok, retry: controller.writeDraftParameters);
    if (!context.mounted) return;
    _toast(context, _resultToast(ok, 'Saved successfully'));
  }

  Future<bool> _afterWrite(
    BuildContext context,
    bool ok, {
    Future<bool> Function()? retry,
  }) async {
    if (ok || !controller.factoryUnlockRequired) return ok;
    // Password is collected during the write when rx[2] is 0x80 or 0x84.
    if (controller.passwordPrompt != null) return false;
    final unlocked = await _promptPasswordUnlock(context);
    if (!unlocked || retry == null || !context.mounted) return false;
    return retry();
  }

  Future<void> _readParameters(BuildContext context) async {
    await controller.readParameters();
    if (!context.mounted) return;
    _toast(
      context,
      controller.lastError == null
          ? 'Read complete'
          : _resultToast(false, 'UART Read'),
    );
  }

  Future<void> _unlockFactory(BuildContext context, String password) async {
    final unlocked = await controller.unlockFactoryMode(password: password);
    if (!context.mounted) return;
    _toast(
      context,
      unlocked
          ? 'Saved successfully'
          : _resultToast(false, 'Factory mode unlock failed'),
    );
  }

  Future<void> _clearPassword(BuildContext context) async {
    final ok = await controller.clearBmsPassword();
    if (!context.mounted) return;
    _toast(context, _resultToast(ok, 'Saved successfully'));
  }

  Future<bool> _promptPasswordUnlock(BuildContext context) async {
    final password = await showDialog<String>(
      context: context,
      builder: (context) => const _PasswordUnlockDialog(),
    );
    if (password == null) return false;
    return controller.unlockFactoryMode(password: password);
  }

  String _resultToast(bool ok, String success) {
    if (ok) return success;
    final error = controller.lastError ?? '';
    if (error.contains('0x84') || controller.lastFactoryStatus == 0x84) {
      return '0x84: Rejected';
    }
    if (error.toLowerCase().contains('timed out') ||
        error.toLowerCase().contains('no uart')) {
      return 'No UART response';
    }
    return error.isEmpty ? 'No UART response' : error;
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ConnectionActionsCard extends StatelessWidget {
  const _ConnectionActionsCard({
    required this.controller,
    required this.canWrite,
    required this.onRead,
    required this.onWrite,
  });

  final BmsController controller;
  final bool canWrite;
  final VoidCallback onRead;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final busy = controller.loadingParameters || controller.savingToBms;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Connection & Actions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onRead,
                    icon: controller.loadingParameters
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download),
                    label: const Text('UART Read'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy || !canWrite ? null : onWrite,
                    icon: controller.savingToBms
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload),
                    label: const Text('UART Write'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChemistryCard extends StatelessWidget {
  const _ChemistryCard({required this.controller, required this.onChanged});

  final BmsController controller;
  final ValueChanged<BatteryChemistry> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = controller.parameters;
    final cells = current?.cellCount ?? controller.cellCount;
    final target = current == null
        ? null
        : FactoryDefaultProfile.forPack(
            chemistry: controller.selectedChemistry,
            cellCount: cells > 0 ? cells : 16,
            current: current,
          ).parameters;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Battery & Chemistry Profile',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SegmentedButton<BatteryChemistry>(
              segments: const [
                ButtonSegment(
                  value: BatteryChemistry.lfp,
                  label: Text('LFP (3.65V)'),
                ),
                ButtonSegment(
                  value: BatteryChemistry.nmc,
                  label: Text('NMC (4.20V)'),
                ),
              ],
              selected: {controller.selectedChemistry},
              onSelectionChanged: controller.savingToBms
                  ? null
                  : (value) => onChanged(value.first),
            ),
            const SizedBox(height: 12),
            Text(
              current == null
                  ? 'Read parameters to compare current vs target cell OV/UV.'
                  : 'Current: OV ${current.cellOverVoltageMv} mV / UV ${current.cellUnderVoltageMv} mV\n'
                        'Target: OV ${target!.cellOverVoltageMv} mV / UV ${target.cellUnderVoltageMv} mV',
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
        padding: const EdgeInsets.all(16),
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

class _CapacityCard extends StatelessWidget {
  const _CapacityCard({required this.parameters});

  final BmsParameters? parameters;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nominal & Cycle Capacity',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              parameters == null
                  ? 'Read parameters to show pack capacities.'
                  : 'Nominal ${parameters!.designCapacityAh.toStringAsFixed(2)} Ah  •  '
                        'Cycle ${parameters!.cycleCapacityAh.toStringAsFixed(2)} Ah',
            ),
          ],
        ),
      ),
    );
  }
}

class _SocCalibrationCard extends StatelessWidget {
  const _SocCalibrationCard({required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    final info = controller.basicInfo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SOC Calibration',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              info == null
                  ? 'Connect to a BMS to set or calibrate SOC.'
                  : 'RSOC ${info.socPercent}%  •  '
                        '${info.residualCapacityAh.toStringAsFixed(2)} Ah remaining  •  '
                        '${info.packVoltageV.toStringAsFixed(2)} V',
            ),
            const SizedBox(height: 12),
            SocCalibrateButton(controller: controller),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Voltage & Current Protections',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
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

class _UnlockFactoryCard extends StatefulWidget {
  const _UnlockFactoryCard({
    required this.controller,
    required this.onUnlock,
    required this.onClearPassword,
  });

  final BmsController controller;
  final ValueChanged<String> onUnlock;
  final VoidCallback onClearPassword;

  @override
  State<_UnlockFactoryCard> createState() => _UnlockFactoryCardState();
}

class _UnlockFactoryCardState extends State<_UnlockFactoryCard> {
  late final TextEditingController _password;

  @override
  void initState() {
    super.initState();
    _password = TextEditingController(text: JbdPassword.defaultPassword);
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final canClear =
        controller.factoryModeUnlocked || controller.sessionPassword != null;
    final status = controller.lastFactoryStatus;
    final ok = status == JbdConstants.statusOk;
    final rejected = status == JbdConstants.statusModifyFailed;

    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: const Text('Password & Factory Mode'),
        subtitle: const Text('Unlock, password, and clear controls'),
        trailing: status == null
            ? const Icon(Icons.expand_more)
            : Chip(
                label: Text(
                  ok
                      ? '0x00 OK'
                      : (rejected
                            ? '0x84 Rejected'
                            : '0x${status.toRadixString(16).padLeft(2, '0')}'),
                ),
                backgroundColor: ok
                    ? const Color(0xFF14532D)
                    : Theme.of(context).colorScheme.errorContainer,
                labelStyle: TextStyle(
                  color: ok
                      ? Colors.white
                      : Theme.of(context).colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
        children: [
          TextField(
            controller: _password,
            maxLength: 6,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password Input',
              hintText: '000000',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final hint in JbdPassword.autoTryPasswords)
                ActionChip(
                  label: Text(hint.isEmpty ? 'blank' : hint),
                  onPressed: () => setState(() => _password.text = hint),
                ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: controller.savingToBms
                ? null
                : () => widget.onUnlock(_password.text),
            icon: const Icon(Icons.lock_open),
            label: const Text('Unlock Factory Mode'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: controller.savingToBms || !canClear
                ? null
                : widget.onClearPassword,
            child: const Text('Clear Password'),
          ),
        ],
      ),
    );
  }
}

class _PasswordUnlockDialog extends StatefulWidget {
  const _PasswordUnlockDialog();

  @override
  State<_PasswordUnlockDialog> createState() => _PasswordUnlockDialogState();
}

class _PasswordUnlockDialogState extends State<_PasswordUnlockDialog> {
  late final TextEditingController _password;

  @override
  void initState() {
    super.initState();
    _password = TextEditingController(text: JbdPassword.defaultPassword);
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Unlock Factory Mode'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _password,
            maxLength: 6,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'BMS password',
              hintText: '000000',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final hint in JbdPassword.autoTryPasswords)
                ActionChip(
                  label: Text(hint.isEmpty ? 'blank' : hint),
                  onPressed: () => setState(() => _password.text = hint),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _password.text.trim()),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}

class _FactoryResetCard extends StatelessWidget {
  const _FactoryResetCard({required this.controller, required this.onFinished});

  final BmsController controller;
  final Future<bool> Function(bool ok) onFinished;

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
                backgroundColor: const Color(0xFFEF4444),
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

    var ok = await controller.factoryReset();
    if (!context.mounted) return;
    ok = await onFinished(ok);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Saved successfully'
              : ((controller.lastError ?? '').contains('0x84')
                    ? '0x84: Rejected'
                    : (controller.lastError ?? 'Factory reset failed')),
        ),
      ),
    );
  }
}
