import 'package:flutter/material.dart';

import '../app_identity.dart';
import '../models/connection_mode.dart';
import '../protocol/jbd_password.dart';
import '../services/bms_controller.dart';
import '../services/plan_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/ble_reconnect_card.dart';
import '../widgets/connection_status_pill.dart';
import '../widgets/pro_password_dialog.dart';
import '../widgets/uart_alert_banner.dart';
import 'parameters_screen.dart';
import 'realtime_screen.dart';
import 'service_logs_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.themeController,
    required this.widgetController,
    required this.planController,
  });

  final BmsController controller;
  final ThemeController themeController;
  final WidgetController widgetController;
  final PlanController planController;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.passwordPrompt = _requestPasswordFromUi;
    widget.controller.addListener(_onController);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onController());
  }

  @override
  void dispose() {
    widget.controller.passwordPrompt = null;
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  Future<String?> _requestPasswordFromUi() async {
    if (!mounted) return null;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _DashboardPasswordDialog(),
    );
  }

  void _onController() {
    if (!mounted) return;
    if (widget.controller.consumeOpenRealtime()) {
      setState(() => _index = 0);
    }
    if (widget.controller.pendingBatteryOptimizationPrompt) {
      showBatteryOptimizationPrompt(context, widget.controller);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.controller,
        widget.themeController,
        widget.planController,
      ]),
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(AppIdentity.name),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: () async {
                  await widget.controller.refresh();
                  await widget.controller.readParameters();
                },
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Disconnect',
                onPressed: () async {
                  await widget.controller.userDisconnect();
                  if (context.mounted) {
                    Navigator.of(context).maybePop();
                  }
                },
                icon: const Icon(Icons.link_off),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    ConnectionStatusPill(status: widget.controller.linkStatus),
                    const Spacer(),
                    Text(
                      widget.controller.connectionMode.label,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              if (widget.controller.reconnecting)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Text(
                    widget.controller.statusMessage ??
                        'Out of range — Reconnecting...',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: UartAlertBanner(controller: widget.controller),
              ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [
                    widget.controller.basicInfo == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                widget.controller.lastError ??
                                    widget.controller.statusMessage ??
                                    'Waiting for BMS data...',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : RealtimeScreen(
                            controller: widget.controller,
                            planController: widget.planController,
                          ),
                    ParametersScreen(
                      controller: widget.controller,
                      pane: ParametersPane.settings,
                      themeController: widget.themeController,
                      widgetController: widget.widgetController,
                      planController: widget.planController,
                    ),
                    ServiceLogsScreen(
                      controller: widget.controller,
                      themeController: widget.themeController,
                      widgetController: widget.widgetController,
                      planController: widget.planController,
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (value) async {
              if (value == 2 && widget.planController.isFree) {
                final unlocked = await promptProUnlock(
                  context,
                  widget.planController,
                );
                if (!unlocked || !mounted) return;
              }
              setState(() => _index = value);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.monitor_heart_outlined),
                selectedIcon: Icon(Icons.monitor_heart),
                label: 'Monitor',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune),
                label: 'Settings',
              ),
              NavigationDestination(
                icon: Icon(Icons.build_outlined),
                selectedIcon: Icon(Icons.build),
                label: 'Service & Logs',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardPasswordDialog extends StatefulWidget {
  const _DashboardPasswordDialog();

  @override
  State<_DashboardPasswordDialog> createState() =>
      _DashboardPasswordDialogState();
}

class _DashboardPasswordDialogState extends State<_DashboardPasswordDialog> {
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
      title: const Text('BMS password'),
      content: TextField(
        controller: _password,
        maxLength: 6,
        obscureText: true,
        decoration: const InputDecoration(
          labelText: 'BMS password',
          hintText: '000000',
        ),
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
