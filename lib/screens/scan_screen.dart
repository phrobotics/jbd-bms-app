import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_identity.dart';
import '../models/connection_mode.dart';
import '../protocol/jbd_constants.dart';
import '../services/bluetooth_service.dart';
import '../services/bms_controller.dart';
import '../services/plan_controller.dart';
import '../services/theme_controller.dart';
import '../services/widget_controller.dart';
import '../widgets/ble_device_card.dart';
import '../widgets/ble_reconnect_card.dart';
import '../widgets/connection_mode_switcher.dart';
import 'dashboard_screen.dart';
import 'qr_scan_screen.dart';
import 'settings_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({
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
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _dashboardOpen = false;

  BmsController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_onController);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeOpenRealtime();
      _maybePromptBattery();
    });
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    _maybeOpenRealtime();
    _maybePromptBattery();
  }

  Future<void> _maybePromptBattery() async {
    if (!mounted || !controller.pendingBatteryOptimizationPrompt) return;
    await showBatteryOptimizationPrompt(context, controller);
  }

  Future<void> _maybeOpenRealtime() async {
    if (!mounted || _dashboardOpen) return;
    if (!controller.openRealtimeRequested) return;
    if (!(controller.isConnected ||
        controller.reconnecting ||
        controller.basicInfo != null)) {
      return;
    }
    controller.consumeOpenRealtime();
    await _openDashboard();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final usbMode = controller.connectionMode == BmsLinkMode.usb;
        return Scaffold(
          appBar: AppBar(
            title: const Text(AppIdentity.name),
            actions: [
              if (!usbMode)
                IconButton(
                  key: const Key('scan_qr_appbar'),
                  tooltip: 'Scan QR',
                  onPressed: controller.connecting ? null : _openScanQr,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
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
                        themeController: widget.themeController,
                        controller: controller,
                        widgetController: widget.widgetController,
                        planController: widget.planController,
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
              if (!usbMode && controller.scannedQr != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _ScannedBmsCard(
                    controller: controller,
                    onConnect: () => controller.connectScannedQr(),
                    onDisconnect: controller.userDisconnect,
                    onRetry: controller.retryScannedQr,
                  ),
                ),
              Flexible(
                fit: FlexFit.loose,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'UART V4  •  ${JbdConstants.uartBaudRate} bps 8N1',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 14),
                          ConnectionModeSwitcher(
                            controller: controller,
                            compact: true,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            controller.statusMessage ??
                                (usbMode
                                    ? 'Plug in a USB-to-UART adapter, then connect.'
                                    : 'Scan for a JBD / Xiaoxiang Bluetooth module, then connect.'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          if (!usbMode) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const Key('scan_qr_button'),
                              onPressed: controller.connecting
                                  ? null
                                  : _openScanQr,
                              icon: const Icon(Icons.qr_code_scanner),
                              label: const Text('Scan QR'),
                            ),
                          ],
                          const SizedBox(height: 14),
                          BleReconnectControls(
                            controller: controller,
                            onOpenRealtime: _openDashboard,
                          ),
                          if (kIsWeb) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Web preview',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Chrome cannot use Android BLE or USB-OTG. Load mock connected data to click through Monitor, Settings, and Service & Logs.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton(
                                  key: const Key('web_preview_ble'),
                                  onPressed: () => _startWebPreview(
                                    context,
                                    BmsLinkMode.ble,
                                  ),
                                  child: const Text('Preview Connected BLE'),
                                ),
                                FilledButton(
                                  key: const Key('web_preview_usb'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF38BDF8),
                                    foregroundColor: const Color(0xFF082F49),
                                  ),
                                  onPressed: () => _startWebPreview(
                                    context,
                                    BmsLinkMode.usb,
                                  ),
                                  child: const Text(
                                    'Preview Connected USB (OTG)',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (controller.lastError != null)
                _ErrorBanner(
                  message: controller.lastError!,
                  onOpenSettings: controller.lastError!.contains('settings')
                      ? controller.openPermissionSettings
                      : null,
                ),
              Expanded(
                child: usbMode
                    ? _UsbDeviceList(
                        controller: controller,
                        onConnect: (deviceId) =>
                            _connectUsb(context, deviceId: deviceId),
                      )
                    : _BleDeviceList(
                        controller: controller,
                        onConnect: (device) => controller.connect(device),
                        onDisconnect: controller.userDisconnect,
                      ),
              ),
            ],
          ),
          floatingActionButton: usbMode
              ? FloatingActionButton.extended(
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: const Color(0xFF082F49),
                  onPressed: controller.connecting
                      ? null
                      : () => _connectUsb(context),
                  icon: controller.connecting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.usb),
                  label: Text(
                    controller.connecting ? 'Connecting' : 'Connect USB',
                  ),
                )
              : FloatingActionButton.extended(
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

  Future<void> _openScanQr() async {
    final permission = await controller.permissions.ensureCameraPermission();
    if (!permission.granted) {
      controller.reportError(
        permission.permanentlyDenied
            ? 'Camera permission is permanently denied. Open system settings to scan a BMS QR code.'
            : 'Camera permission is required to scan a BMS QR code.',
      );
      return;
    }
    if (!mounted) return;
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const QrScanScreen()),
    );
    if (!mounted || raw == null || raw.trim().isEmpty) return;
    await controller.applyScannedQr(raw);
  }

  Future<void> _startWebPreview(BuildContext context, BmsLinkMode mode) async {
    await controller.startWebPreview(mode);
    if (!context.mounted) return;
    await _openDashboardIfConnected(context);
  }

  Future<void> _connectUsb(BuildContext context, {int? deviceId}) async {
    await controller.connectUsb(deviceId: deviceId);
    if (!context.mounted) return;
    await _openDashboardIfConnected(context);
  }

  Future<void> _openDashboardIfConnected(BuildContext context) async {
    if (!controller.isConnected) return;
    await _openDashboard();
  }

  Future<void> _openDashboard() async {
    if (_dashboardOpen || !mounted) return;
    _dashboardOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DashboardScreen(
          controller: controller,
          themeController: widget.themeController,
          widgetController: widget.widgetController,
          planController: widget.planController,
        ),
      ),
    );
    _dashboardOpen = false;
    if (!mounted) return;
    if (controller.connectionMode == BmsLinkMode.usb &&
        controller.isConnected) {
      await controller.disconnect();
    }
  }
}

class _ScannedBmsCard extends StatelessWidget {
  const _ScannedBmsCard({
    required this.controller,
    required this.onConnect,
    required this.onDisconnect,
    required this.onRetry,
  });

  final BmsController controller;
  final VoidCallback onConnect;
  final Future<void> Function() onDisconnect;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final qr = controller.scannedQr!;
    final match = controller.matchedScannedDevice;
    final id = match?.id ?? qr.mac ?? qr.displayId;
    final linkState = controller.bleCardStateFor(id);
    final inRange = controller.scannedQrInRange;
    final searching = controller.qrSearching || controller.scanning;
    final showRetry =
        !inRange && !searching && linkState == BleCardLinkState.disconnected;

    return BleDeviceCard(
      key: const Key('scanned_bms_card'),
      title: match?.name ?? qr.displayLabel,
      subtitle: qr.displayId,
      linkState: searching && !inRange
          ? BleCardLinkState.disconnected
          : linkState,
      outOfRangeMessage: showRetry
          ? 'Device not in range — Tap Retry'
          : (searching && !inRange ? 'Looking for scanned BMS...' : null),
      onConnect: inRange ? onConnect : null,
      onDisconnect: () {
        onDisconnect();
      },
      onRetry: showRetry
          ? () {
              onRetry();
            }
          : null,
      connectKey: const Key('scanned_bms_connect'),
      disconnectKey: const Key('scanned_bms_disconnect'),
    );
  }
}

class _BleDeviceList extends StatelessWidget {
  const _BleDeviceList({
    required this.controller,
    required this.onConnect,
    required this.onDisconnect,
  });

  final BmsController controller;
  final ValueChanged<JbdScanDevice> onConnect;
  final Future<void> Function() onDisconnect;

  @override
  Widget build(BuildContext context) {
    final scanned = controller.scannedQr;
    final devices = controller.devices.where((device) {
      if (scanned == null) return true;
      return !scanned.matches(id: device.id, deviceName: device.name);
    }).toList();

    if (devices.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            controller.scanning
                ? 'Looking for nearby Bluetooth devices...'
                : (scanned != null
                      ? 'Nearby BMS modules will appear here after the scan.'
                      : 'No devices yet. Tap Scan, Scan QR, and allow Bluetooth and location.'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: devices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final device = devices[index];
        return BleDeviceCard(
          title: device.name,
          subtitle:
              '${device.id}  •  ${device.rssi} dBm'
              '${device.likelyBms ? '  •  likely BMS' : ''}',
          likelyBms: device.likelyBms,
          linkState: controller.bleCardStateFor(device.id),
          onConnect: controller.connecting ? null : () => onConnect(device),
          onDisconnect: () {
            onDisconnect();
          },
          connectKey: Key('ble_connect_${device.id}'),
          disconnectKey: Key('ble_disconnect_${device.id}'),
        );
      },
    );
  }
}

class _UsbDeviceList extends StatelessWidget {
  const _UsbDeviceList({required this.controller, required this.onConnect});

  final BmsController controller;
  final ValueChanged<int> onConnect;

  @override
  Widget build(BuildContext context) {
    if (!controller.usbSupported) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'USB-OTG serial is available on Android phones.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (controller.usbDevices.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'No USB-to-UART adapter detected. Plug in a CH340, CP2102, FTDI, or PL2303 cable.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: controller.refreshUsbDevices,
                child: const Text('Refresh USB devices'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: controller.usbDevices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final device = controller.usbDevices[index];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.usb),
            title: Text(device.name),
            subtitle: Text(device.idLabel),
            trailing: const Icon(Icons.chevron_right),
            onTap: controller.connecting
                ? null
                : () => onConnect(device.deviceId),
          ),
        );
      },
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
