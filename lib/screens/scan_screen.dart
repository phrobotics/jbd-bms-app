import 'package:flutter/material.dart';

import '../app_identity.dart';
import '../protocol/jbd_constants.dart';
import '../services/bluetooth_service.dart';
import '../services/bms_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import 'dashboard_screen.dart';
import 'settings_screen.dart';

class ScanScreen extends StatelessWidget {
  const ScanScreen({
    super.key,
    required this.controller,
    required this.themeController,
    required this.widgetController,
  });

  final BmsController controller;
  final ThemeController themeController;
  final WidgetController widgetController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(AppIdentity.name),
            actions: [
              if (controller.scanning)
                IconButton(
                  tooltip: 'Stop scan',
                  onPressed: controller.stopScan,
                  icon: const Icon(Icons.stop),
                ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(
                        themeController: themeController,
                        controller: controller,
                        widgetController: widgetController,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.settings),
              ),
            ],
          ),
          body: Column(
            children: [
              _Header(controller: controller),
              if (controller.lastError != null)
                _ErrorBanner(
                  message: controller.lastError!,
                  onOpenSettings: controller.lastError!.contains('settings')
                      ? controller.openPermissionSettings
                      : null,
                ),
              Expanded(
                child: controller.devices.isEmpty
                    ? _EmptyState(scanning: controller.scanning)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: controller.devices.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final device = controller.devices[index];
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                device.likelyBms
                                    ? Icons.battery_charging_full
                                    : Icons.bluetooth,
                                color: device.likelyBms
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              title: Text(device.name),
                              subtitle: Text(
                                '${device.id}  •  ${device.rssi} dBm'
                                '${device.likelyBms ? '  •  likely BMS' : ''}',
                              ),
                              trailing: controller.connecting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: controller.connecting
                                  ? null
                                  : () => _connect(context, device),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: controller.scanning || controller.connecting
                ? null
                : controller.startScan,
            icon: controller.scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.bluetooth_searching),
            label: Text(controller.scanning ? 'Scanning' : 'Scan'),
          ),
        );
      },
    );
  }

  Future<void> _connect(BuildContext context, JbdScanDevice device) async {
    await controller.connect(device);
    if (!context.mounted) return;
    if (controller.isConnected) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DashboardScreen(
            controller: controller,
            themeController: themeController,
            widgetController: widgetController,
          ),
        ),
      );
      await controller.disconnect();
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'UART V4  •  ${JbdConstants.uartBaudRate} bps 8N1',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            controller.statusMessage ??
                'Scan for a JBD / Xiaoxiang Bluetooth module, then connect.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.scanning});

  final bool scanning;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          scanning
              ? 'Looking for nearby Bluetooth devices...'
              : 'No devices yet. Tap Scan and allow Bluetooth and location.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.onOpenSettings});

  final String message;
  final Future<void> Function()? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.error_outline),
        title: Text(message),
        trailing: onOpenSettings == null
            ? null
            : TextButton(
                onPressed: onOpenSettings,
                child: const Text('Settings'),
              ),
      ),
    );
  }
}
