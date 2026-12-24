import 'package:flutter/material.dart';

import '../app_identity.dart';
import '../models/connection_mode.dart';
import '../services/bms_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/ble_reconnect_card.dart';
import '../widgets/connection_status_pill.dart';
import '../widgets/diagnostic_report_card.dart';
import '../widgets/uart_alert_banner.dart';
import 'information_screen.dart';
import 'parameters_screen.dart';
import 'realtime_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.themeController,
    required this.widgetController,
  });

  final BmsController controller;
  final ThemeController themeController;
  final WidgetController widgetController;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onController());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    super.dispose();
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
      animation: widget.controller,
      builder: (context, _) {
        final info = widget.controller.basicInfo;
        return Scaffold(
          appBar: AppBar(
            title: const Text(AppIdentity.name),
            actions: [
              IconButton(
                tooltip: 'Panic / Write Report',
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      child: DiagnosticReportCard(
                        store: widget.controller.diagnostics,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.analytics_outlined),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(
                        themeController: widget.themeController,
                        controller: widget.controller,
                        widgetController: widget.widgetController,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.settings),
              ),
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
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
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
                child: info == null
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
                    : IndexedStack(
                        index: _index,
                        children: [
                          RealtimeScreen(controller: widget.controller),
                          ParametersScreen(controller: widget.controller),
                          InformationScreen(controller: widget.controller),
                        ],
                      ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.speed_outlined),
                selectedIcon: Icon(Icons.speed),
                label: 'Real-Time',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune),
                label: 'Parameters',
              ),
              NavigationDestination(
                icon: Icon(Icons.info_outline),
                selectedIcon: Icon(Icons.info),
                label: 'Information',
              ),
            ],
          ),
        );
      },
    );
  }
}
