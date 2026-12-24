import 'package:flutter/material.dart';

import '../app_identity.dart';
import '../services/bms_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/ble_reconnect_card.dart';
import '../widgets/diagnostic_report_card.dart';
import '../widgets/widget_settings_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.controller,
    required this.widgetController,
  });

  final ThemeController themeController;
  final BmsController controller;
  final WidgetController widgetController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([themeController, controller]),
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              Card(
                child: SwitchListTile(
                  key: const Key('dark_mode_switch'),
                  title: const Text('Dark Mode'),
                  subtitle: Text(
                    themeController.isDarkMode
                        ? 'Dark theme is on. Light Mode is off.'
                        : 'Light theme is on. Dark Mode is off.',
                  ),
                  secondary: Icon(
                    themeController.isDarkMode
                        ? Icons.dark_mode
                        : Icons.light_mode,
                  ),
                  value: themeController.isDarkMode,
                  onChanged: themeController.setDarkMode,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'This Dark / Light choice is saved and restored when ${AppIdentity.name} is closed and opened again.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: BleReconnectControls(controller: controller),
                ),
              ),
              const SizedBox(height: 12),
              WidgetSettingsSection(controller: widgetController),
              const SizedBox(height: 12),
              DiagnosticReportCard(store: controller.diagnostics),
            ],
          ),
        );
      },
    );
  }
}
