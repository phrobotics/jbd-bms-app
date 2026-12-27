import 'package:flutter/material.dart';

import '../services/bms_controller.dart';
import '../services/plan_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/clear_bms_password_button.dart';
import '../widgets/diagnostic_report_card.dart';
import '../widgets/uart_log_viewer.dart';
import '../widgets/upgrade_pro.dart';
import 'information_screen.dart';
import 'parameters_screen.dart';

class ServiceLogsScreen extends StatelessWidget {
  const ServiceLogsScreen({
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
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: planController,
      builder: (context, _) {
        if (planController.isFree) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [UpgradeProCard(planController: planController)],
          );
        }
        return _proLogs(context);
      },
    );
  }

  Widget _proLogs(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BMS Password',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Clear the BMS password over USB-UART at 9600 bps 8N1.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ClearBmsPasswordButton(controller: controller),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ParametersScreen(
          controller: controller,
          pane: ParametersPane.service,
          themeController: themeController,
          widgetController: widgetController,
          embedded: true,
        ),
        const SizedBox(height: 12),
        UartLogViewer(controller: controller),
        const SizedBox(height: 12),
        DiagnosticReportCard(store: controller.diagnostics),
        const SizedBox(height: 12),
        InformationScreen(controller: controller, embedded: true),
      ],
    );
  }
}
