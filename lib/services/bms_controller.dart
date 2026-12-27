import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/basic_info.dart';
import '../models/battery_chemistry.dart';
import '../models/bms_parameters.dart';
import '../models/bms_qr_code.dart';
import '../models/cell_voltages.dart';
import '../models/connection_mode.dart';
import '../models/diagnostic_report.dart';
import '../models/factory_defaults.dart';
import '../models/mos_control.dart';
import '../models/parameter_reset.dart';
import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';
import '../protocol/jbd_parameters.dart';
import '../protocol/jbd_password.dart';
import '../protocol/jbd_soc.dart';
import '../protocol/uart_debug_entry.dart';
import 'bluetooth_service.dart';
import 'discharge_ah_tracker.dart';
import 'jbd_transport.dart';
import 'last_bms_store.dart';
import 'permission_service.dart';
import 'usb_serial_service.dart';
import 'web_preview_data.dart';
import 'widget_controller.dart';

class BmsController extends ChangeNotifier {
  BmsController({
    JbdBluetoothService? bluetooth,
    JbdUsbSerialService? usb,
    PermissionService? permissions,
    LastBmsStore? lastBmsStore,
    this.widgets,
  }) : bluetooth = bluetooth ?? JbdBluetoothService(),
       usb = usb ?? JbdUsbSerialService(),
       permissions = permissions ?? PermissionService(),
       lastBmsStore = lastBmsStore ?? LastBmsStore() {
    ahTest.addListener(notifyListeners);
  }

  final JbdBluetoothService bluetooth;
  final JbdUsbSerialService usb;
  final PermissionService permissions;
  final LastBmsStore lastBmsStore;
  final DiagnosticReportStore diagnostics = DiagnosticReportStore();
  final DischargeAhTracker ahTest = DischargeAhTracker();
  WidgetController? widgets;

  final List<JbdScanDevice> devices = [];
  final List<String> logs = [];
  final List<UartDebugEntry> uartDebugLog = [];

  void clearUartDebugLog() {
    uartDebugLog.clear();
    notifyListeners();
  }

  BasicInfo? basicInfo;
  CellVoltages? cellVoltages;
  BmsParameters? parameters;
  BmsParameters? draftParameters;
  BatteryChemistry selectedChemistry = BatteryChemistry.lfp;
  String? hardwareVersion;
  String? deviceName;
  String? macAddress;
  String? lastError;
  String? statusMessage;
  String? successMessage;
  bool scanning = false;
  bool connecting = false;
  bool polling = false;
  bool resetting = false;
  bool loadingParameters = false;
  bool writingParameters = false;
  bool unlockingFactory = false;
  bool clearingPassword = false;
  bool calibratingSoc = false;
  bool factoryUnlockRequired = false;
  bool factoryModeUnlocked = false;
  bool uartDirectConnectRequired = false;
  bool uartBannerDismissed = false;
  BmsLinkMode connectionMode = BmsLinkMode.ble;
  int? lastFactoryStatus;
  String? sessionPassword;
  List<JbdUsbDeviceInfo> usbDevices = [];
  bool autoReconnectEnabled = false;
  bool reconnectPaused = false;
  bool reconnecting = false;
  bool openRealtimeRequested = false;
  bool pendingBatteryOptimizationPrompt = false;
  String? rememberedDeviceId;
  String? rememberedDeviceName;
  BmsLinkMode rememberedMode = BmsLinkMode.ble;
  BmsQrCode? scannedQr;
  bool qrSearching = false;
  String? connectingDeviceId;

  /// UI hook used to pause a write and collect the BMS password after auto-try fails.
  Future<String?> Function()? passwordPrompt;

  StreamSubscription<List<JbdScanDevice>>? _scanSub;
  StreamSubscription<String>? _bleLogSub;
  StreamSubscription<String>? _usbLogSub;
  StreamSubscription<UartDebugEntry>? _blePacketSub;
  StreamSubscription<UartDebugEntry>? _usbPacketSub;
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  Future<void>? _refreshFuture;
  int _pollPauseCount = 0;
  int _reconnectAttempt = 0;
  bool _reconnectInFlight = false;
  bool _handlingLinkLoss = false;
  bool _webPreviewConnected = false;
  static const _reconnectBackoffSeconds = [2, 4, 8, 16, 30];

  JbdTransport get transport =>
      connectionMode == BmsLinkMode.usb ? usb : bluetooth;

  bool get isWebPreview => kIsWeb;
  bool get isConnected => kIsWeb ? _webPreviewConnected : transport.isConnected;
  bool get savingToBms =>
      writingParameters ||
      resetting ||
      unlockingFactory ||
      calibratingSoc ||
      clearingPassword;

  bool get usbPasswordClearReady =>
      connectionMode == BmsLinkMode.usb &&
      (kIsWeb ? _webPreviewConnected : usb.isConnected);
  bool get usbSupported => kIsWeb || usb.isSupported;

  BmsLinkStatus get linkStatus {
    if (kIsWeb) {
      if (!_webPreviewConnected) return BmsLinkStatus.disconnected;
      return connectionMode == BmsLinkMode.usb
          ? BmsLinkStatus.connectedUsb
          : BmsLinkStatus.connectedBle;
    }
    if (usb.permissionNeeded && connectionMode == BmsLinkMode.usb) {
      return BmsLinkStatus.permissionNeeded;
    }
    if (usb.isConnected) return BmsLinkStatus.connectedUsb;
    if (bluetooth.isConnected) return BmsLinkStatus.connectedBle;
    if (reconnecting) return BmsLinkStatus.reconnecting;
    return BmsLinkStatus.disconnected;
  }

  bool get hasRememberedBle =>
      rememberedMode == BmsLinkMode.ble &&
      rememberedDeviceId != null &&
      rememberedDeviceId!.isNotEmpty;

  JbdScanDevice? get matchedScannedDevice {
    final qr = scannedQr;
    if (qr == null) return null;
    for (final device in devices) {
      if (qr.matches(id: device.id, deviceName: device.name)) {
        return device;
      }
    }
    return null;
  }

  bool get scannedQrInRange {
    final qr = scannedQr;
    if (qr == null) return false;
    if (matchedScannedDevice != null) return true;
    if (isConnected &&
        macAddress != null &&
        qr.matches(id: macAddress!, deviceName: deviceName ?? '')) {
      return true;
    }
    return false;
  }

  BleCardLinkState bleCardStateFor(String? id) {
    final connectingThis =
        (connecting || reconnecting) &&
        (id == null ||
            BmsQrCode.idsMatch(connectingDeviceId, id) ||
            BmsQrCode.idsMatch(macAddress, id) ||
            BmsQrCode.idsMatch(rememberedDeviceId, id) ||
            (scannedQr != null &&
                scannedQr!.matches(
                  id: id,
                  deviceName: deviceName ?? rememberedDeviceName ?? '',
                )));
    if (connectingThis) return BleCardLinkState.connecting;
    if (isConnected &&
        connectionMode == BmsLinkMode.ble &&
        (id == null ||
            BmsQrCode.idsMatch(macAddress, id) ||
            BmsQrCode.idsMatch(rememberedDeviceId, id) ||
            (scannedQr != null &&
                scannedQr!.matches(id: id, deviceName: deviceName ?? '')))) {
      return BleCardLinkState.connected;
    }
    return BleCardLinkState.disconnected;
  }

  int get cellCount {
    final configured = parameters?.cellCount ?? 0;
    if (configured > 0) return configured;
    return basicInfo?.cellCount ?? 0;
  }

  CellVoltages? get visibleCells {
    final cells = cellVoltages;
    if (cells == null) return null;
    return cells.limitedTo(cellCount);
  }

  String get modelId =>
      (hardwareVersion != null && hardwareVersion!.trim().isNotEmpty)
      ? hardwareVersion!.trim()
      : 'JBD UART V4';

  Future<void> initialize() async {
    await ahTest.load();
    if (kIsWeb) {
      await refreshUsbDevices();
      statusMessage =
          'Web preview. Use Preview Connected BLE or Preview Connected USB (OTG).';
      notifyListeners();
      return;
    }
    _bleLogSub ??= bluetooth.logs.listen(_appendLog);
    _usbLogSub ??= usb.logs.listen(_appendLog);
    _blePacketSub ??= bluetooth.packets.listen(_appendPacket);
    _usbPacketSub ??= usb.packets.listen(_appendPacket);
    bluetooth.onUnexpectedDisconnect = _onBleLinkLost;
    usb.onDevicesChanged = _onUsbDevicesChanged;
    usb.onUnplugged = _onUsbUnplugged;
    await usb.startWatching();
    await restoreLastBms();
  }

  Future<void> restoreLastBms() async {
    final record = await lastBmsStore.load();
    if (record == null) return;
    rememberedDeviceId = record.deviceId;
    rememberedDeviceName = record.name;
    rememberedMode = record.mode;
    autoReconnectEnabled = record.autoReconnect;
    notifyListeners();
    if (record.isBle &&
        record.autoReconnect &&
        !reconnectPaused &&
        !bluetooth.isConnected &&
        connectionMode == BmsLinkMode.ble) {
      reconnecting = true;
      statusMessage = 'Out of range — Reconnecting...';
      notifyListeners();
      await widgets?.publishReconnecting(
        info: basicInfo,
        deviceName: rememberedDeviceName,
      );
      await widgets?.setBleMonitoring(true);
      unawaited(tryReconnectNow());
    }
  }

  void requestOpenRealtime() {
    openRealtimeRequested = true;
    notifyListeners();
  }

  bool consumeOpenRealtime() {
    if (!openRealtimeRequested) return false;
    openRealtimeRequested = false;
    return true;
  }

  void _appendLog(String line) {
    logs.insert(0, line);
    if (logs.length > 80) {
      logs.removeLast();
    }
    notifyListeners();
  }

  void _onUsbDevicesChanged() {
    unawaited(_handleUsbDevicesChanged());
  }

  Future<void> _handleUsbDevicesChanged() async {
    await refreshUsbDevices();
    // Samsung and some OTG stacks enumerate the adapter a moment after attach.
    if (usbDevices.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await refreshUsbDevices();
    }
    if (connectionMode != BmsLinkMode.usb || connecting || usb.isConnected) {
      return;
    }
    if (usbDevices.isEmpty) {
      statusMessage = 'USB-OTG mode. Plug in a USB-to-UART adapter.';
      notifyListeners();
      return;
    }
    statusMessage =
        'USB adapter detected. Tap Connect USB and allow access when Android asks.';
    notifyListeners();
  }

  void _onUsbUnplugged() {
    unawaited(_handleUsbUnplugged());
  }

  Future<void> _handleUsbUnplugged() async {
    await refreshUsbDevices();
    if (connectionMode != BmsLinkMode.usb) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    polling = false;
    basicInfo = null;
    cellVoltages = null;
    parameters = null;
    draftParameters = null;
    hardwareVersion = null;
    deviceName = null;
    macAddress = null;
    lastError =
        'USB cable unplugged. Reconnect the USB-to-UART adapter and tap Connect USB.';
    statusMessage = 'USB unplugged';
    notifyListeners();
    await widgets?.publishDisconnected();
  }

  void _appendPacket(UartDebugEntry entry) {
    uartDebugLog.add(entry);
    while (uartDebugLog.where((item) => item.isPacket).length > 40) {
      uartDebugLog.removeAt(0);
    }
    notifyListeners();
  }

  Future<void> startWebPreview(BmsLinkMode mode) async {
    if (!kIsWeb) return;
    connectionMode = mode;
    _webPreviewConnected = true;
    connecting = false;
    scanning = false;
    lastError = null;
    reconnecting = false;
    deviceName = mode == BmsLinkMode.usb
        ? WebPreviewData.usbName
        : WebPreviewData.bleName;
    macAddress = mode == BmsLinkMode.usb ? 'USB-OTG' : WebPreviewData.bleId;
    rememberedDeviceId = macAddress;
    rememberedDeviceName = deviceName;
    rememberedMode = mode;
    autoReconnectEnabled = mode == BmsLinkMode.ble;
    hardwareVersion = 'SP16S-PREVIEW';
    _setBasicInfo(WebPreviewData.basicInfo());
    cellVoltages = WebPreviewData.cells();
    parameters = WebPreviewData.parameters();
    draftParameters = parameters;
    selectedChemistry = parameters!.inferredChemistry;
    uartDebugLog
      ..clear()
      ..addAll(WebPreviewData.uartLog());
    statusMessage = mode == BmsLinkMode.usb
        ? 'Connected via USB'
        : 'Connected to ${WebPreviewData.bleName}';
    notifyListeners();
  }

  Future<bool> startScan() async {
    if (kIsWeb) {
      scanning = false;
      qrSearching = false;
      statusMessage =
          'Web preview cannot scan Bluetooth. Tap Preview Connected BLE.';
      notifyListeners();
      return true;
    }
    lastError = null;
    final permission = await permissions.ensureBluetoothPermissions();
    if (!permission.granted) {
      lastError = permission.permanentlyDenied
          ? 'Bluetooth and location permissions are permanently denied. Open system settings to continue.'
          : 'Bluetooth and location permissions are required to scan for a JBD BMS.';
      notifyListeners();
      return false;
    }

    scanning = true;
    devices.clear();
    statusMessage = 'Scanning for JBD BMS modules...';
    notifyListeners();

    await _scanSub?.cancel();
    _scanSub = bluetooth.scan().listen((results) {
      devices
        ..clear()
        ..addAll(results);
      notifyListeners();
    });

    Future<void>.delayed(const Duration(seconds: 12), () {
      if (scanning) {
        scanning = false;
        qrSearching = false;
        if (scannedQr != null && !scannedQrInRange) {
          statusMessage = 'Device not in range — Tap Retry';
        } else {
          statusMessage = devices.isEmpty
              ? 'No Bluetooth devices found'
              : 'Scan complete';
        }
        notifyListeners();
      }
    });
    return true;
  }

  void reportError(String message) {
    lastError = message;
    notifyListeners();
  }

  Future<void> applyScannedQr(String raw) async {
    scannedQr = BmsQrCode.parse(raw);
    lastError = null;
    if (!scannedQr!.hasIdentifier) {
      lastError =
          'This QR code does not contain a BMS address, MAC, or serial number.';
      notifyListeners();
      return;
    }
    statusMessage = 'Scanned BMS ${scannedQr!.displayId}';
    notifyListeners();
    await retryScannedQr();
  }

  Future<void> retryScannedQr() async {
    if (scannedQr == null) return;
    qrSearching = true;
    lastError = null;
    statusMessage = 'Looking for scanned BMS ${scannedQr!.displayId}...';
    notifyListeners();
    if (connectionMode != BmsLinkMode.ble) {
      await setConnectionMode(BmsLinkMode.ble);
    }
    final started = await startScan();
    if (!started) {
      qrSearching = false;
      notifyListeners();
    }
  }

  Future<void> connectScannedQr() async {
    final match = matchedScannedDevice;
    if (match != null) {
      await connect(match);
      return;
    }
    final mac = scannedQr?.mac;
    if (mac != null && mac.isNotEmpty) {
      await connectBleId(mac, name: scannedQr?.displayLabel);
      return;
    }
    lastError = 'Device not in range — Tap Retry';
    statusMessage = lastError;
    notifyListeners();
  }

  Future<void> connectBleId(String id, {String? name}) async {
    if (kIsWeb) {
      await startWebPreview(BmsLinkMode.ble);
      return;
    }
    reconnectPaused = false;
    _cancelReconnect();
    connecting = true;
    connectingDeviceId = id;
    lastError = null;
    connectionMode = BmsLinkMode.ble;
    statusMessage = 'Connecting to ${name ?? id}...';
    notifyListeners();

    try {
      await stopScan();
      await usb.disconnect();
      final found = await bluetooth.findById(id);
      if (found == null) {
        throw JbdTimeoutException('Device not in range — Tap Retry');
      }
      await _openBleSession(
        device: found.device,
        name: name ?? found.name,
        id: found.id,
      );
    } catch (error) {
      lastError = error.toString();
      statusMessage = 'Connection failed';
      reconnecting = false;
      await bluetooth.disconnect();
    } finally {
      connecting = false;
      connectingDeviceId = null;
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    if (kIsWeb) {
      scanning = false;
      qrSearching = false;
      notifyListeners();
      return;
    }
    await bluetooth.stopScan();
    scanning = false;
    qrSearching = false;
    notifyListeners();
  }

  Future<void> setConnectionMode(BmsLinkMode mode) async {
    if (kIsWeb) {
      if (_webPreviewConnected) {
        await startWebPreview(mode);
      } else {
        connectionMode = mode;
        lastError = null;
        statusMessage = mode == BmsLinkMode.usb
            ? 'Web preview USB-OTG mode. Tap Preview Connected USB (OTG).'
            : 'Web preview Bluetooth mode. Tap Preview Connected BLE.';
        notifyListeners();
        await refreshUsbDevices();
      }
      return;
    }
    if (connectionMode == mode) return;
    _cancelReconnect();
    reconnecting = false;
    if (isConnected) {
      await disconnect();
    }
    connectionMode = mode;
    lastError = null;
    statusMessage = mode == BmsLinkMode.usb
        ? 'USB-OTG mode. Plug in a USB-to-UART adapter.'
        : 'Bluetooth mode. Scan for a JBD BMS.';
    notifyListeners();
    if (mode == BmsLinkMode.usb) {
      await refreshUsbDevices();
    }
  }

  Future<void> refreshUsbDevices() async {
    if (kIsWeb) {
      usbDevices = [WebPreviewData.usbDevice()];
      notifyListeners();
      return;
    }
    usbDevices = await usb.listDevices();
    notifyListeners();
  }

  Future<void> connect(JbdScanDevice scanDevice) async {
    if (kIsWeb) {
      await startWebPreview(BmsLinkMode.ble);
      return;
    }
    reconnectPaused = false;
    _cancelReconnect();
    connecting = true;
    connectingDeviceId = scanDevice.id;
    lastError = null;
    connectionMode = BmsLinkMode.ble;
    statusMessage = 'Connecting to ${scanDevice.name}...';
    notifyListeners();

    try {
      await stopScan();
      await usb.disconnect();
      await _openBleSession(
        device: scanDevice.device,
        name: scanDevice.name,
        id: scanDevice.id,
      );
    } catch (error) {
      lastError = error.toString();
      statusMessage = 'Connection failed';
      reconnecting = false;
      await bluetooth.disconnect();
    } finally {
      connecting = false;
      connectingDeviceId = null;
      notifyListeners();
    }
  }

  Future<void> connectRemembered() async {
    final id = rememberedDeviceId;
    if (id == null || rememberedMode != BmsLinkMode.ble) return;
    reconnectPaused = false;
    autoReconnectEnabled = true;
    await lastBmsStore.setAutoReconnect(true);
    connectionMode = BmsLinkMode.ble;
    reconnecting = true;
    statusMessage = 'Connecting to ${rememberedDeviceName ?? id}...';
    notifyListeners();
    await tryReconnectNow();
  }

  Future<void> _openBleSession({
    required BluetoothDevice device,
    required String name,
    required String id,
    bool autoConnect = false,
  }) async {
    if (!bluetooth.isConnected) {
      await bluetooth.connect(device, autoConnect: autoConnect);
    }
    deviceName = name;
    macAddress = id;
    rememberedDeviceId = id;
    rememberedDeviceName = name;
    rememberedMode = BmsLinkMode.ble;
    autoReconnectEnabled = true;
    reconnectPaused = false;
    reconnecting = false;
    _reconnectAttempt = 0;
    await lastBmsStore.save(
      deviceId: id,
      name: name,
      mode: BmsLinkMode.ble,
      autoReconnect: true,
    );
    await refresh();
    await readHardwareVersion();
    await readParameters();
    _startPolling();
    statusMessage = 'Connected to $name';
    await widgets?.setBleMonitoring(true);
    await _maybePromptBatteryOptimization();
  }

  Future<bool> connectUsb({int? deviceId}) async {
    if (kIsWeb) {
      await startWebPreview(BmsLinkMode.usb);
      return true;
    }
    connecting = true;
    lastError = null;
    connectionMode = BmsLinkMode.usb;
    statusMessage = 'Connecting over USB-OTG...';
    notifyListeners();

    try {
      await stopScan();
      _cancelReconnect();
      reconnecting = false;
      await widgets?.setBleMonitoring(false);
      await bluetooth.disconnect();
      await usb.connect(deviceId: deviceId);
      deviceName = usb.connectedName ?? 'USB UART';
      macAddress = 'USB-OTG';
      rememberedDeviceId = 'USB-OTG';
      rememberedDeviceName = deviceName;
      rememberedMode = BmsLinkMode.usb;
      await lastBmsStore.save(
        deviceId: 'USB-OTG',
        name: deviceName ?? 'USB UART',
        mode: BmsLinkMode.usb,
        autoReconnect: autoReconnectEnabled,
      );
      await refresh();
      if (basicInfo == null) {
        lastError = lastError == null || lastError!.isEmpty
            ? JbdConstants.usbNoRxHint
            : lastError;
        if (!(lastError ?? '').contains('0 RX bytes')) {
          lastError = '${lastError!} ${JbdConstants.usbNoRxHint}';
        }
      }
      await readHardwareVersion();
      await readParameters();
      _startPolling();
      statusMessage = basicInfo == null
          ? 'USB port open, waiting for BMS reply'
          : 'Connected via USB';
      uartDirectConnectRequired = false;
      uartBannerDismissed = false;
      return true;
    } catch (error) {
      lastError = error.toString();
      statusMessage = usb.permissionNeeded
          ? 'Permission Needed'
          : 'USB connection failed';
      await usb.disconnect();
      return false;
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  Future<bool> switchToUsbOtg() async {
    uartBannerDismissed = true;
    await setConnectionMode(BmsLinkMode.usb);
    return connectUsb();
  }

  void dismissUartBanner() {
    uartBannerDismissed = true;
    notifyListeners();
  }

  Future<void> userDisconnect() async {
    reconnectPaused = true;
    reconnecting = false;
    _cancelReconnect();
    await widgets?.setBleMonitoring(false);
    await disconnect();
  }

  Future<void> forgetBms() async {
    reconnectPaused = false;
    reconnecting = false;
    autoReconnectEnabled = false;
    rememberedDeviceId = null;
    rememberedDeviceName = null;
    rememberedMode = BmsLinkMode.ble;
    _cancelReconnect();
    await lastBmsStore.forget();
    await widgets?.setBleMonitoring(false);
    await disconnect();
  }

  Future<void> setAutoReconnect(bool enabled) async {
    autoReconnectEnabled = enabled;
    await lastBmsStore.setAutoReconnect(enabled);
    if (!enabled) {
      _cancelReconnect();
      if (reconnecting) {
        reconnecting = false;
        await widgets?.setBleMonitoring(false);
        await widgets?.publishDisconnected();
        statusMessage = 'Disconnected';
      }
    } else if (!isConnected &&
        hasRememberedBle &&
        !reconnectPaused &&
        connectionMode == BmsLinkMode.ble) {
      reconnecting = true;
      statusMessage = 'Out of range — Reconnecting...';
      unawaited(tryReconnectNow());
    }
    notifyListeners();
  }

  Future<void> tryReconnectNow() async {
    if (kIsWeb) return;
    if (_reconnectInFlight || connecting || bluetooth.isConnected) return;
    if (!reconnecting || reconnectPaused || !autoReconnectEnabled) return;
    if (connectionMode != BmsLinkMode.ble || !hasRememberedBle) return;

    final id = rememberedDeviceId!;
    final name = rememberedDeviceName ?? id;
    _reconnectInFlight = true;
    connecting = true;
    connectingDeviceId = id;
    statusMessage = 'Out of range — Reconnecting...';
    notifyListeners();

    try {
      final permission = await permissions.ensureBluetoothPermissions();
      if (!permission.granted) {
        throw JbdProtocolException('Bluetooth permissions are required');
      }
      try {
        await bluetooth.connectById(id, autoConnect: true);
      } catch (_) {
        await bluetooth.disconnect();
        final found = await bluetooth.findById(id);
        if (found == null) {
          throw JbdTimeoutException('BMS $id is not in range');
        }
        await bluetooth.connect(found.device);
      }
      await _openBleSession(
        device: bluetooth.connectedDevice ?? bluetooth.deviceFromId(id),
        name: name,
        id: id,
      );
    } catch (_) {
      lastError = null;
      statusMessage = 'Out of range — Reconnecting...';
      await bluetooth.disconnect();
      await widgets?.publishReconnecting(info: basicInfo, deviceName: name);
      _scheduleReconnect();
    } finally {
      connecting = false;
      connectingDeviceId = null;
      _reconnectInFlight = false;
      notifyListeners();
    }
  }

  Future<void> acceptBatteryOptimizationPrompt() async {
    pendingBatteryOptimizationPrompt = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ph_battery_opt_prompted', true);
    await permissions.requestIgnoreBatteryOptimizations();
    notifyListeners();
  }

  Future<void> dismissBatteryOptimizationPrompt() async {
    pendingBatteryOptimizationPrompt = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ph_battery_opt_prompted', true);
    notifyListeners();
  }

  Future<void> disconnect() async {
    if (kIsWeb) {
      _webPreviewConnected = false;
      basicInfo = null;
      cellVoltages = null;
      parameters = null;
      draftParameters = null;
      hardwareVersion = null;
      deviceName = null;
      macAddress = null;
      statusMessage = 'Web preview disconnected';
      notifyListeners();
      return;
    }
    _pollPauseCount = 0;
    _pollTimer?.cancel();
    _pollTimer = null;
    polling = false;
    if (!reconnecting) {
      _cancelReconnect();
    }
    await bluetooth.disconnect();
    await usb.disconnect();
    basicInfo = null;
    cellVoltages = null;
    parameters = null;
    draftParameters = null;
    hardwareVersion = null;
    deviceName = null;
    macAddress = null;
    successMessage = null;
    factoryUnlockRequired = false;
    factoryModeUnlocked = false;
    uartDirectConnectRequired = false;
    uartBannerDismissed = false;
    lastFactoryStatus = null;
    sessionPassword = null;
    statusMessage = 'Disconnected';
    notifyListeners();
    await widgets?.publishDisconnected();
  }

  Future<void> refresh() {
    if (!isConnected || savingToBms || _pollPauseCount > 0) {
      return Future<void>.value();
    }
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;

    final future = _refreshBody();
    _refreshFuture = future;
    return future.whenComplete(() {
      if (identical(_refreshFuture, future)) {
        _refreshFuture = null;
      }
    });
  }

  Future<void> _refreshBody() async {
    if (!isConnected) return;
    if (kIsWeb) {
      if (basicInfo == null) {
        _setBasicInfo(WebPreviewData.basicInfo());
      } else {
        ahTest.onReading(basicInfo);
      }
      cellVoltages ??= WebPreviewData.cells();
      lastError = null;
      notifyListeners();
      return;
    }
    try {
      final infoResponse = await transport.send(
        JbdRequest.read(JbdConstants.cmdBasicInfo),
      );
      _setBasicInfo(BasicInfo.fromResponse(infoResponse));

      final cellResponse = await transport.send(
        JbdRequest.read(JbdConstants.cmdCellVoltages),
      );
      cellVoltages = CellVoltages.fromResponse(cellResponse);
      lastError = null;
      await widgets?.publishFromBms(
        basicInfo,
        connected: isConnected,
        deviceName: deviceName,
      );
    } catch (error) {
      lastError = error.toString();
      if (connectionMode == BmsLinkMode.usb && transport.lastRxHex.isEmpty) {
        lastError = '$lastError ${JbdConstants.usbNoRxHint}';
      }
      if (!isConnected) {
        if (reconnecting) {
          await widgets?.publishReconnecting(
            info: basicInfo,
            deviceName: deviceName ?? rememberedDeviceName,
          );
        } else {
          await widgets?.publishDisconnected();
        }
      }
    }
    notifyListeners();
  }

  Future<void> readParameters() async {
    if (!isConnected) return;
    if (kIsWeb) {
      parameters = WebPreviewData.parameters();
      draftParameters = parameters;
      selectedChemistry = parameters!.inferredChemistry;
      lastError = null;
      notifyListeners();
      return;
    }
    loadingParameters = true;
    notifyListeners();
    try {
      await _beginExclusiveUart();
      parameters = await _readParametersFromDevice();
      draftParameters = parameters;
      selectedChemistry = parameters!.inferredChemistry;
      lastError = null;
    } catch (error) {
      lastError = error.toString();
    } finally {
      loadingParameters = false;
      _endExclusiveUart();
      notifyListeners();
    }
  }

  Future<void> readHardwareVersion() async {
    if (!isConnected) return;
    if (kIsWeb) {
      hardwareVersion = 'SP16S-PREVIEW';
      notifyListeners();
      return;
    }
    try {
      final response = await transport.send(
        JbdRequest.read(JbdConstants.cmdHardwareVersion),
      );
      if (response.isOk && response.data.isNotEmpty) {
        hardwareVersion = _decodeAscii(response.data);
      }
    } catch (_) {
      hardwareVersion ??= modelId;
    }
    notifyListeners();
  }

  void setChemistry(BatteryChemistry chemistry) {
    selectedChemistry = chemistry;
    final current = draftParameters ?? parameters;
    if (current != null) {
      draftParameters = FactoryDefaultProfile.forPack(
        chemistry: chemistry,
        cellCount: current.cellCount > 0 ? current.cellCount : cellCount,
        current: current,
      ).parameters;
    }
    notifyListeners();
  }

  void updateDraft(BmsParameters draft) {
    draftParameters = draft;
    notifyListeners();
  }

  Future<bool> writeChemistryProfile([BatteryChemistry? chemistry]) async {
    final target = chemistry ?? selectedChemistry;
    final current = parameters;
    if (current == null) {
      lastError = 'Read parameters before applying a chemistry profile';
      notifyListeners();
      return false;
    }
    final profile = FactoryDefaultProfile.forPack(
      chemistry: target,
      cellCount: current.cellCount > 0 ? current.cellCount : cellCount,
      current: current,
    );
    if (kIsWeb) {
      parameters = profile.parameters;
      draftParameters = profile.parameters;
      selectedChemistry = target;
      successMessage = '${target.shortLabel} defaults written to the BMS.';
      statusMessage = successMessage;
      lastError = null;
      notifyListeners();
      return true;
    }
    return _writeRegisters(
      profile.registers,
      success: '${target.shortLabel} defaults written to the BMS.',
      verify: (confirmed) =>
          confirmed.inferredChemistry == target &&
          confirmed.cellOverVoltageMv == profile.parameters.cellOverVoltageMv,
    );
  }

  Future<bool> writeCellCount(int count) async {
    if (count < 4 || count > 24) {
      lastError = 'Cell count must be between 4S and 24S';
      notifyListeners();
      return false;
    }
    final current = parameters;
    if (current == null) {
      lastError = 'Read parameters before changing cell count';
      notifyListeners();
      return false;
    }
    final profile = FactoryDefaultProfile.forPack(
      chemistry: selectedChemistry,
      cellCount: count,
      current: current.copyWith(cellCount: count),
    );
    final registers = <int, int>{
      0x2F: count,
      0x20: profile.registers[0x20]!,
      0x21: profile.registers[0x21]!,
      0x22: profile.registers[0x22]!,
      0x23: profile.registers[0x23]!,
    };
    return _writeRegisters(
      registers,
      success: 'Cell count updated to ${count}S.',
      verify: (confirmed) => confirmed.cellCount == count,
    );
  }

  /// Write remaining capacity for [targetSoc] (0–100), then re-read 0x03.
  Future<bool> setSocPercent(int targetSoc) {
    return _calibrateSoc(targetSoc.clamp(0, 100), syncFull: false);
  }

  /// Set remaining capacity to nominal so RSOC reports 100%.
  Future<bool> calibrateSocToFull() {
    return _calibrateSoc(100, syncFull: true);
  }

  Future<bool> _calibrateSoc(int targetSoc, {required bool syncFull}) async {
    if (!isConnected) {
      lastError = 'Connect to a BMS before setting SOC';
      notifyListeners();
      return false;
    }
    final info = basicInfo;
    if (info == null) {
      lastError = 'Read basic info before setting SOC';
      notifyListeners();
      return false;
    }
    final nominalAh = info.nominalCapacityAh > 0
        ? info.nominalCapacityAh
        : (parameters?.designCapacityAh ?? 0);
    if (nominalAh <= 0) {
      lastError =
          'Nominal capacity is unknown. Read basic info or parameters first.';
      notifyListeners();
      return false;
    }

    if (kIsWeb) {
      _setBasicInfo(
        WebPreviewData.basicInfo(
          socPercent: targetSoc,
          chargeMosOn: info.chargeMosOn,
          dischargeMosOn: info.dischargeMosOn,
        ),
      );
      successMessage =
          'Web preview SOC set to $targetSoc%. Android builds write register 0xE0.';
      statusMessage = successMessage;
      notifyListeners();
      return true;
    }

    final remainingRaw = JbdSocCodec.remainingRawFromSoc(
      socPercent: targetSoc,
      nominalAh: nominalAh,
    );
    final request = JbdSocCodec.writeRemainingCapacity(remainingRaw);

    calibratingSoc = true;
    lastError = null;
    successMessage = null;
    statusMessage = syncFull
        ? 'Calibrating SOC to 100%...'
        : 'Setting SOC to $targetSoc%...';
    notifyListeners();

    var succeeded = false;
    try {
      await _beginExclusiveUart();
      transport.logStep(
        'SOC SET target=$targetSoc% remaining=${JbdSocCodec.rawToMah(remainingRaw)} mAh '
        '($remainingRaw x 10mAh) nominal=${nominalAh.toStringAsFixed(2)} Ah '
        'TX ${request.hex}',
      );
      await _enterFactoryMode(password: sessionPassword);
      transport.logStep(
        'SOC SET write remaining capacity register 0xE0 TX ${request.hex}',
      );
      final response = await _sendWrite(request);
      transport.logStep(
        'SOC SET 0xE0 RX ${transport.lastRxHex.isEmpty ? response.hex : transport.lastRxHex} '
        'status=0x${_statusByte(response).toRadixString(16).padLeft(2, '0')}',
      );
      if (_statusByte(response) != JbdConstants.statusOk) {
        _recordResponseFailure(
          stage: DiagnosticStage.writeReg,
          response: response,
          message:
              'Remaining-capacity write 0xE0 rejected. ${JbdSocCodec.unsupportedWriteMessage} '
              'RX ${transport.lastRxHex}',
        );
        throw Exception(JbdSocCodec.unsupportedWriteMessage);
      }

      if (factoryModeUnlocked) {
        transport.logStep(
          'SOC SET exit factory mode: write 0x01 payload 28 28',
        );
        await _exitFactoryMode(save: true);
      }

      await Future<void>.delayed(const Duration(milliseconds: 1500));
      transport.logStep('SOC SET re-read basic info 0x03');
      final infoResponse = await transport.send(
        JbdRequest.read(JbdConstants.cmdBasicInfo),
      );
      _setBasicInfo(BasicInfo.fromResponse(infoResponse));
      transport.logStep(
        'SOC SET 0x03 RX ${transport.lastRxHex.isEmpty ? infoResponse.hex : transport.lastRxHex} '
        'RSOC=${basicInfo!.socPercent}% remaining=${basicInfo!.residualCapacityAh.toStringAsFixed(2)} Ah',
      );
      try {
        final cellResponse = await transport.send(
          JbdRequest.read(JbdConstants.cmdCellVoltages),
        );
        cellVoltages = CellVoltages.fromResponse(cellResponse);
      } catch (_) {}
      await widgets?.publishFromBms(
        basicInfo,
        connected: isConnected,
        deviceName: deviceName,
      );
      succeeded = true;
      successMessage = syncFull
          ? 'SOC calibrated. BMS reports ${basicInfo!.socPercent}% / '
                '${basicInfo!.residualCapacityAh.toStringAsFixed(2)} Ah.'
          : 'SOC updated. BMS reports ${basicInfo!.socPercent}% / '
                '${basicInfo!.residualCapacityAh.toStringAsFixed(2)} Ah.';
      statusMessage = successMessage;
    } catch (error) {
      lastError = error.toString().contains(JbdSocCodec.unsupportedWriteMessage)
          ? JbdSocCodec.unsupportedWriteMessage
          : error.toString();
      if (lastError != JbdSocCodec.unsupportedWriteMessage &&
          (error is JbdStatusException ||
              lastError!.contains('0x80') ||
              lastError!.contains('0x81') ||
              lastError!.contains('0x84'))) {
        lastError = JbdSocCodec.unsupportedWriteMessage;
      }
      statusMessage = 'SOC set / calibrate failed';
      transport.logStep('SOC SET failed: $lastError');
      if (factoryModeUnlocked) {
        try {
          await _exitFactoryMode(save: false);
        } catch (_) {}
      }
    } finally {
      calibratingSoc = false;
      _endExclusiveUart();
      notifyListeners();
    }
    return succeeded;
  }

  Future<bool> writeDraftParameters() async {
    final draft = draftParameters;
    if (draft == null) {
      lastError = 'No parameter values to write';
      notifyListeners();
      return false;
    }
    final registers = draft.toRegisterMap();
    return _writeRegisters(
      registers,
      success: 'Parameters written to the BMS.',
      verify: (confirmed) => _confirmedRegistersMatch(confirmed, registers),
    );
  }

  Future<bool> _writeRegisters(
    Map<int, int> registers, {
    required String success,
    required bool Function(BmsParameters confirmed) verify,
  }) async {
    return _runExclusiveWrite(
      success: success,
      write: () => _writeFactoryProfile(
        FactoryDefaultProfile(
          chemistry: selectedChemistry,
          cellCount: registers[0x2F] ?? cellCount,
          parameters: parameters ?? draftParameters!,
          registers: registers,
        ),
      ),
      verify: verify,
    );
  }

  Future<bool> _runExclusiveWrite({
    required Future<void> Function() write,
    required bool Function(BmsParameters confirmed) verify,
    required String success,
    bool factoryReset = false,
  }) async {
    final previousParameters = parameters;
    final previousDraft = draftParameters;
    final previousChemistry = selectedChemistry;

    if (kIsWeb) {
      successMessage = success;
      statusMessage = success;
      lastError = null;
      notifyListeners();
      return true;
    }

    writingParameters = true;
    if (factoryReset) {
      resetting = true;
      statusMessage = 'Restoring factory default settings...';
    } else {
      statusMessage = 'Writing to BMS...';
    }
    lastError = null;
    successMessage = null;
    notifyListeners();

    var succeeded = false;
    try {
      await _beginExclusiveUart();
      await write();
      await Future<void>.delayed(JbdConstants.writeSettle);
      final confirmed = await _readParametersFromDevice();
      if (!verify(confirmed)) {
        throw Exception(
          'Parameters were re-read, but they do not match the values written to the BMS',
        );
      }
      parameters = confirmed;
      draftParameters = confirmed;
      selectedChemistry = confirmed.inferredChemistry;
      successMessage = success;
      statusMessage = success;
      succeeded = true;
    } catch (error) {
      parameters = previousParameters;
      draftParameters = previousDraft;
      selectedChemistry = previousChemistry;
      lastError = error.toString();
      if (error is FactoryModeLockedException) {
        factoryUnlockRequired = true;
      }
      if (uartDirectConnectRequired) {
        lastError = JbdPassword.usbUartFallbackPrompt;
      }
      if (factoryReset) {
        statusMessage = 'Factory reset failed';
      }
    } finally {
      writingParameters = false;
      if (factoryReset) {
        resetting = false;
      }
      _endExclusiveUart();
      notifyListeners();
    }
    if (succeeded) {
      await refresh();
    }
    return succeeded;
  }

  bool _confirmedRegistersMatch(
    BmsParameters confirmed,
    Map<int, int> registers,
  ) {
    final actual = confirmed.toRegisterMap();
    for (final entry in registers.entries) {
      final value = actual[entry.key];
      if (value == null) continue;
      if (value != entry.value) return false;
    }
    return true;
  }

  String _decodeAscii(List<int> data) {
    var bytes = data;
    if (bytes.isNotEmpty && bytes.first == bytes.length - 1) {
      bytes = bytes.sublist(1);
    }
    return String.fromCharCodes(
      bytes.where((value) => value >= 32 && value < 127),
    ).trim();
  }

  Future<void> setMos({
    required bool chargeOn,
    required bool dischargeOn,
  }) async {
    final action = MosControlAction.fromDesiredState(
      chargeOn: chargeOn,
      dischargeOn: dischargeOn,
    );
    statusMessage = action.label;
    notifyListeners();
    if (kIsWeb) {
      final info = basicInfo;
      if (info != null) {
        _setBasicInfo(
          WebPreviewData.basicInfo(
            socPercent: info.socPercent,
            chargeMosOn: chargeOn,
            dischargeMosOn: dischargeOn,
          ),
        );
      }
      notifyListeners();
      return;
    }
    try {
      final response = await transport.send(MosControl.request(action));
      final result = MosControl.fromResponse(response, action);
      if (!result.success) {
        throw Exception(
          'MOS command failed with status 0x${result.status.toRadixString(16)}',
        );
      }
      await refresh();
    } catch (error) {
      lastError = error.toString();
      notifyListeners();
    }
  }

  /// Restore company default protection settings.
  ///
  /// JBD UART V4 has no native restore-defaults opcode, so this writes the
  /// LFP/NMC profile for the current cell count, then re-reads parameters.
  Future<bool> factoryReset() async {
    final current = parameters;
    if (current == null) {
      lastError = 'Read parameters before restoring factory defaults';
      notifyListeners();
      return false;
    }
    final cells = current.cellCount > 0 ? current.cellCount : cellCount;
    if (cells < 1) {
      lastError = 'Cell count is unknown; cannot build a default profile';
      notifyListeners();
      return false;
    }

    final chemistry = selectedChemistry;
    return _runExclusiveWrite(
      factoryReset: true,
      success: 'BMS restored to factory defaults.',
      write: () async {
        var restored = false;
        if (JbdConstants.supportsNativeFactoryReset) {
          restored = await _tryNativeFactoryReset();
        }
        if (!restored) {
          final profile = FactoryDefaultProfile.forPack(
            chemistry: chemistry,
            cellCount: cells,
            current: current,
          );
          await _writeFactoryProfile(profile);
        }
      },
      verify: (confirmed) {
        final expected = FactoryDefaultProfile.forPack(
          chemistry: chemistry,
          cellCount: confirmed.cellCount,
          current: confirmed,
        );
        return confirmed.matchesFactoryProfile(expected.parameters);
      },
    );
  }

  Future<ParameterResetResult> clearProtectionAndHistory() async {
    if (kIsWeb) {
      successMessage = 'Web preview: protection and history clear skipped.';
      statusMessage = successMessage;
      notifyListeners();
      return _finishReset(const [], true);
    }
    resetting = true;
    notifyListeners();
    final steps = <ParameterReset>[];
    try {
      steps.add(
        await _runResetStep(
          ParameterReset.clearProtectionRequest(),
          ParameterResetStep.clearProtection,
        ),
      );
      steps.add(
        await _runResetStep(
          ParameterReset.clearHistoryRequest(),
          ParameterResetStep.clearHistory,
        ),
      );
      await refresh();
      return _finishReset(steps, steps.every((step) => step.success));
    } catch (error) {
      lastError = error.toString();
      return _finishReset(steps, false);
    }
  }

  Future<bool> _tryNativeFactoryReset() async {
    // Reserved for boards that later expose a restore-defaults opcode.
    return false;
  }

  Future<bool> unlockFactoryMode({
    String? password,
    bool clearPasswordAfter = false,
  }) async {
    if (!isConnected) {
      lastError = 'Connect to a BMS before unlocking factory mode';
      notifyListeners();
      return false;
    }

    if (kIsWeb) {
      factoryModeUnlocked = true;
      factoryUnlockRequired = false;
      successMessage = clearPasswordAfter
          ? 'Web preview: factory mode unlocked and password cleared.'
          : 'Web preview: factory mode unlocked.';
      statusMessage = successMessage;
      notifyListeners();
      return true;
    }

    unlockingFactory = true;
    lastError = null;
    successMessage = null;
    statusMessage = 'Unlocking factory mode...';
    notifyListeners();

    await _beginExclusiveUart();
    var entered = false;
    try {
      await _enterFactoryMode(password: password ?? sessionPassword);
      entered = true;
      if (clearPasswordAfter) {
        await _clearPasswordAfterUnlock();
      }
      successMessage = clearPasswordAfter
          ? 'Factory mode unlocked and password cleared.'
          : 'Factory mode unlocked.';
      statusMessage = successMessage;
      factoryUnlockRequired = false;
      uartDirectConnectRequired = false;
      return true;
    } catch (error) {
      lastError = uartDirectConnectRequired
          ? JbdPassword.usbUartFallbackPrompt
          : error.toString();
      if (error is FactoryModeLockedException) {
        factoryUnlockRequired = true;
      }
      statusMessage = 'Factory mode unlock failed';
      return false;
    } finally {
      if (entered) {
        try {
          await _exitFactoryMode(save: false);
        } catch (error) {
          lastError ??= error.toString();
        }
      }
      unlockingFactory = false;
      _endExclusiveUart();
      notifyListeners();
    }
  }

  Future<bool> clearBmsPassword() async {
    if (!factoryModeUnlocked && sessionPassword == null) {
      lastError =
          'Unlock factory mode with a valid password before clearing it';
      notifyListeners();
      return false;
    }
    return unlockFactoryMode(
      password: sessionPassword,
      clearPasswordAfter: true,
    );
  }

  /// Clear the BMS password over the live USB-OTG UART link.
  ///
  /// Uses the verified 0x09 / J1B2D4 write. If that ACK is rejected, the
  /// existing factory enter (`0x56 0x78`) / exit (`0x28 0x28`) sequence is
  /// tried once and the same clear command is sent again.
  Future<bool> clearBmsPasswordOverUsb() async {
    if (!usbPasswordClearReady) {
      lastError = JbdPassword.usbClearRequired;
      notifyListeners();
      return false;
    }

    if (kIsWeb) {
      uartDebugLog.add(
        UartDebugEntry(
          label: 'TX',
          hex: JbdPassword.clearPasswordRequest().hex,
        ),
      );
      uartDebugLog.add(
        UartDebugEntry(label: 'RX', hex: 'DD 09 00 00 FF F7 77'),
      );
      successMessage = 'Web preview: BMS password clear ACK received.';
      statusMessage = successMessage;
      notifyListeners();
      return true;
    }

    clearingPassword = true;
    lastError = null;
    successMessage = null;
    statusMessage = 'Clearing BMS password over USB-UART...';
    notifyListeners();

    var succeeded = false;
    try {
      await _beginExclusiveUart();
      final cleared = await _sendUsbPasswordClear();
      if (!cleared) {
        transport.logStep(
          'CLEAR_PASSWORD direct 0x09 rejected; retry after factory enter 56 78',
        );
        await _enterFactoryMode(password: sessionPassword);
        final retry = await _sendUsbPasswordClear();
        if (factoryModeUnlocked) {
          transport.logStep(
            'CLEAR_PASSWORD exit factory mode: write 0x01 payload 28 28',
          );
          await _exitFactoryMode(save: true);
        }
        if (!retry) {
          throw Exception(JbdPassword.usbClearUnsupported);
        }
      }
      sessionPassword = null;
      factoryUnlockRequired = false;
      succeeded = true;
      successMessage = 'BMS password cleared over USB-UART.';
      statusMessage = successMessage;
    } catch (error) {
      final tx = transport.lastTxHex.isEmpty ? '--' : transport.lastTxHex;
      final rx = transport.lastRxHex.isEmpty ? '--' : transport.lastRxHex;
      lastError = '${JbdPassword.usbClearUnsupported} TX $tx RX $rx';
      statusMessage = 'Clear BMS password failed';
      transport.logStep('CLEAR_PASSWORD failed: $error TX $tx RX $rx');
      if (factoryModeUnlocked) {
        try {
          await _exitFactoryMode(save: false);
        } catch (_) {}
      }
    } finally {
      clearingPassword = false;
      _endExclusiveUart();
      notifyListeners();
    }
    return succeeded;
  }

  Future<bool> _sendUsbPasswordClear() async {
    final request = JbdPassword.clearPasswordRequest();
    await _prepareFactoryMode();
    transport.logStep(
      'CLEAR_PASSWORD write 0x${JbdConstants.cmdClearPassword.toRadixString(16).padLeft(2, '0')} '
      'payload ${JbdPassword.clearPasswordKey} TX ${request.hex}',
    );
    try {
      final response = await _sendWrite(request);
      final rx = transport.lastRxHex.isEmpty
          ? response.hex
          : transport.lastRxHex;
      transport.logStep(
        'CLEAR_PASSWORD RX $rx status=0x${_statusByte(response).toRadixString(16).padLeft(2, '0')}',
      );
      if (_statusByte(response) == JbdConstants.statusOk) {
        return true;
      }
      _recordResponseFailure(
        stage: DiagnosticStage.unlockPassword,
        response: response,
        message:
            'Clear password rejected with status 0x${_statusByte(response).toRadixString(16).padLeft(2, '0')}. RX $rx',
      );
      return false;
    } catch (error) {
      _recordFailure(stage: DiagnosticStage.unlockPassword, error: error);
      transport.logStep(
        'CLEAR_PASSWORD TX ${transport.lastTxHex} RX ${transport.lastRxHex} failed: $error',
      );
      rethrow;
    }
  }

  Future<void> _writeFactoryProfile(FactoryDefaultProfile profile) async {
    Object? writeError;
    StackTrace? writeStack;

    try {
      await _enterFactoryMode(password: sessionPassword);
      transport.logStep('STEP B Write EEPROM parameters sequentially');
      await _writeProfileViaRegisters(profile);
    } catch (error, stack) {
      writeError = error;
      writeStack = stack;
    } finally {
      if (factoryModeUnlocked) {
        transport.logStep('STEP C Exit factory mode: write 0x01 payload 28 28');
        try {
          await _exitFactoryMode(save: true);
        } catch (error, stack) {
          writeError ??= error;
          writeStack ??= stack;
        }
      }
    }

    if (writeError != null) {
      Error.throwWithStackTrace(writeError, writeStack ?? StackTrace.current);
    }
  }

  Future<void> _prepareFactoryMode() async {
    await transport.waitUntilIdle();
    await Future<void>.delayed(JbdConstants.factoryPrepareDelay);
    transport.flushRx();
  }

  Future<void> _enterFactoryMode({String? password}) async {
    uartDirectConnectRequired = false;
    uartBannerDismissed = false;
    transport.logStep(
      'STEP A Unlock password with 0x06 before factory mode / EEPROM writes',
    );
    await _unlockBeforeFactory(password: password);

    var enter = await _sendEnterFactory();
    lastFactoryStatus = _statusByte(enter);
    if (_statusByte(enter) == JbdConstants.statusOk) {
      factoryModeUnlocked = true;
      factoryUnlockRequired = false;
      uartDirectConnectRequired = false;
      return;
    }

    _recordResponseFailure(
      stage: DiagnosticStage.enterFactory,
      response: enter,
      message: _factoryEnterFailureMessage(enter),
    );

    // rx[2] == 0x80 or 0x84 means the BMS rejected factory mode / is locked.
    if (_isLockStatus(_statusByte(enter))) {
      statusMessage = 'BMS is password-locked. Enter the factory password.';
      notifyListeners();
      final typedPassword = await passwordPrompt?.call();
      if (typedPassword != null) {
        final unlocked = await _tryUnlockPassword(typedPassword);
        if (unlocked) {
          enter = await _sendEnterFactory();
          lastFactoryStatus = _statusByte(enter);
          if (_statusByte(enter) == JbdConstants.statusOk) {
            factoryModeUnlocked = true;
            factoryUnlockRequired = false;
            uartDirectConnectRequired = false;
            sessionPassword = typedPassword;
            return;
          }
          _recordResponseFailure(
            stage: DiagnosticStage.enterFactory,
            response: enter,
            message: _factoryEnterFailureMessage(enter),
          );
        }
      }

      factoryUnlockRequired = true;
      if (_statusByte(enter) == JbdConstants.statusModifyFailed) {
        uartDirectConnectRequired = true;
        uartBannerDismissed = false;
        transport.logStep(JbdPassword.usbUartFallbackPrompt);
      }
      throw FactoryModeLockedException(
        uartDirectConnectRequired
            ? JbdPassword.usbUartFallbackPrompt
            : _factoryEnterFailureMessage(enter),
        rxHex: transport.lastRxHex,
        status: _statusByte(enter),
      );
    }

    throw Exception(_factoryEnterFailureMessage(enter));
  }

  Future<JbdResponse> _sendEnterFactory() async {
    await _prepareFactoryMode();
    transport.logStep(
      'STEP A Enter factory mode: write 0x00 payload 56 78 TX DD 5A 00 02 56 78 FF 30 77',
    );
    try {
      return await _sendWrite(ParameterReset.enterFactoryRequest());
    } catch (error) {
      _recordFailure(stage: DiagnosticStage.enterFactory, error: error);
      rethrow;
    }
  }

  /// Always send UNLOCK_PASSWORD (0x06) before ENTER_FACTORY or EEPROM writes.
  Future<void> _unlockBeforeFactory({String? password}) async {
    final preferred = password ?? sessionPassword;
    if (preferred != null) {
      final unlocked = await _tryUnlockPassword(preferred);
      if (unlocked) return;
    }
    await _autoTryDefaultPasswords(skip: preferred);
  }

  Future<bool> _autoTryDefaultPasswords({String? skip}) async {
    transport.logStep(
      'AUTO_TRY default passwords: 000000, 123456, 1234, 111111, blank/clear',
    );
    for (final candidate in JbdPassword.autoTryPasswords) {
      if (skip != null &&
          JbdPassword.sixAscii(candidate) == JbdPassword.sixAscii(skip)) {
        continue;
      }
      if (await _tryUnlockPassword(candidate)) {
        return true;
      }
    }
    return _tryClearPasswordUnlock();
  }

  int _statusByte(JbdResponse response) {
    if (response.raw.length > 2) return response.raw[2];
    return response.status;
  }

  Future<bool> _tryUnlockPassword(String password) async {
    final label = JbdPassword.labelFor(password);
    final requests = JbdPassword.unlockRequests(password);
    for (var i = 0; i < requests.length; i++) {
      final request = requests[i];
      final format = i == 0
          ? 'raw DD 5A 06 07 06 + 6 numeric bytes'
          : 'fallback DD 5A 06 06 + 6 ASCII';
      await _prepareFactoryMode();
      transport.logStep(
        'UNLOCK_PASSWORD write 0x06 ($format) password=$label TX ${request.hex}',
      );
      try {
        final response = await _sendWrite(request);
        if (_statusByte(response) == JbdConstants.statusOk) {
          sessionPassword = password;
          transport.logStep(
            'UNLOCK_PASSWORD accepted with $format password=$label',
          );
          return true;
        }
        _recordResponseFailure(
          stage: DiagnosticStage.unlockPassword,
          response: response,
          message:
              'Password unlock failed with $format password=$label status 0x${_statusByte(response).toRadixString(16).padLeft(2, '0')}. RX ${transport.lastRxHex}',
        );
      } catch (error) {
        _recordFailure(stage: DiagnosticStage.unlockPassword, error: error);
        transport.logStep(
          'UNLOCK_PASSWORD $format password=$label failed: $error',
        );
      }
    }
    return false;
  }

  Future<bool> _tryClearPasswordUnlock() async {
    await _prepareFactoryMode();
    transport.logStep(
      'UNLOCK_PASSWORD blank/clear: write 0x09 payload J1B2D4 TX ${JbdPassword.clearPasswordRequest().hex}',
    );
    try {
      final response = await _sendWrite(JbdPassword.clearPasswordRequest());
      if (_statusByte(response) == JbdConstants.statusOk) {
        sessionPassword = JbdPassword.blankPassword;
        transport.logStep('UNLOCK_PASSWORD clear-password command accepted');
        return true;
      }
      _recordResponseFailure(
        stage: DiagnosticStage.unlockPassword,
        response: response,
        message:
            'Clear password failed with status 0x${_statusByte(response).toRadixString(16).padLeft(2, '0')}. RX ${transport.lastRxHex}',
      );
    } catch (error) {
      _recordFailure(stage: DiagnosticStage.unlockPassword, error: error);
      transport.logStep('UNLOCK_PASSWORD clear-password failed: $error');
    }
    return false;
  }

  Future<void> _clearPasswordAfterUnlock() async {
    transport.logStep('Clear password: write 0x09 payload J1B2D4');
    final response = await _sendWrite(JbdPassword.clearPasswordRequest());
    if (!response.isOk) {
      _recordResponseFailure(
        stage: DiagnosticStage.unlockPassword,
        response: response,
        message:
            'Clear password failed with status 0x${response.status.toRadixString(16)}. RX ${transport.lastRxHex}',
      );
      throw Exception(
        'Could not clear BMS password. RX ${transport.lastRxHex.isEmpty ? '--' : transport.lastRxHex}',
      );
    }
    sessionPassword = null;
  }

  Future<void> _exitFactoryMode({required bool save}) async {
    await _prepareFactoryMode();
    final request = save
        ? ParameterReset.exitFactorySaveRequest()
        : ParameterReset.exitFactoryKeepRequest();
    try {
      final exit = await _sendWrite(request);
      _throwIfStatusError(exit, 'exit factory mode');
      if (_statusByte(exit) != JbdConstants.statusOk) {
        _recordResponseFailure(
          stage: DiagnosticStage.exitFactory,
          response: exit,
          message:
              'Could not exit factory mode. RX ${transport.lastRxHex} status=0x${exit.status.toRadixString(16)}',
        );
        throw Exception(
          'Could not ${save ? 'save' : 'exit'} factory default settings. RX ${transport.lastRxHex}',
        );
      }
    } catch (error) {
      if (error is JbdTimeoutException ||
          error.toString().toLowerCase().contains('checksum')) {
        _recordFailure(stage: DiagnosticStage.exitFactory, error: error);
      }
      rethrow;
    } finally {
      factoryModeUnlocked = false;
    }
  }

  String _factoryEnterFailureMessage(JbdResponse response) {
    final status = _statusByte(response);
    final rx = transport.lastRxHex.isEmpty ? response.hex : transport.lastRxHex;
    final statusByte = rx
        .split(' ')
        .where((part) => part.isNotEmpty)
        .skip(2)
        .take(1)
        .join();
    return 'Could not enter factory mode to write default settings. '
        'TX ${ParameterReset.enterFactoryRequest().hex} '
        'RX ${rx.isEmpty ? '--' : rx} '
        'status=0x${status.toRadixString(16).padLeft(2, '0')}'
        '${statusByte.isEmpty ? '' : ' rx[2]=0x$statusByte'}';
  }

  bool _isLockStatus(int status) {
    return status == JbdConstants.statusError ||
        status == JbdConstants.statusInvalid ||
        status == JbdConstants.statusPassword ||
        status == JbdConstants.statusModifyFailed;
  }

  void _recordResponseFailure({
    required DiagnosticStage stage,
    required JbdResponse response,
    required String message,
  }) {
    diagnostics.add(
      DiagnosticEntry(
        timestamp: DateTime.now(),
        stage: stage,
        txHex: transport.lastTxHex,
        rxHex: transport.lastRxHex.isEmpty ? response.hex : transport.lastRxHex,
        errorCode:
            '0x${_statusByte(response).toRadixString(16).padLeft(2, '0').toUpperCase()}',
        message: message,
        snapshot: _snapshot(),
      ),
    );
  }

  void _recordFailure({required DiagnosticStage stage, required Object error}) {
    if (error is FactoryModeLockedException) {
      // The failing factory/password response was already recorded.
      return;
    }
    final text = error.toString();
    final errorCode = error is JbdTimeoutException
        ? 'TIMEOUT'
        : (text.toLowerCase().contains('checksum') ? 'CHECKSUM' : 'ERROR');
    diagnostics.add(
      DiagnosticEntry(
        timestamp: DateTime.now(),
        stage: stage,
        txHex: transport.lastTxHex,
        rxHex: transport.lastRxHex,
        errorCode: errorCode,
        message: text,
        snapshot: _snapshot(),
      ),
    );
  }

  BatterySnapshot _snapshot() {
    return BatterySnapshot(
      cellMillivolts: List<int>.from(cellVoltages?.millivolts ?? const <int>[]),
      temperaturesC: List<double>.from(
        basicInfo?.temperaturesC ?? const <double>[],
      ),
      protectionBits: basicInfo?.protection.bits ?? 0,
      protectionLabels: List<String>.from(
        basicInfo?.protection.activeLabels ?? const <String>[],
      ),
    );
  }

  Future<void> _writeProfileViaRegisters(FactoryDefaultProfile profile) async {
    final addresses = profile.registers.keys.toList()
      ..sort((a, b) {
        if (a == 0x2F) return -1;
        if (b == 0x2F) return 1;
        return a.compareTo(b);
      });
    for (final address in addresses) {
      try {
        final response = await _sendWrite(
          JbdParameterCodec.writeRegister(address, profile.registers[address]!),
        );
        _throwIfStatusError(
          response,
          'write register 0x${address.toRadixString(16)}',
        );
        if (_statusByte(response) != JbdConstants.statusOk) {
          _recordResponseFailure(
            stage: DiagnosticStage.writeReg,
            response: response,
            message:
                'Failed to write register 0x${address.toRadixString(16)}. RX ${transport.lastRxHex}',
          );
          throw Exception(
            'Failed to write register 0x${address.toRadixString(16)}. RX ${transport.lastRxHex}',
          );
        }
      } catch (error) {
        if (error is JbdTimeoutException ||
            error.toString().toLowerCase().contains('checksum')) {
          _recordFailure(stage: DiagnosticStage.writeReg, error: error);
        }
        rethrow;
      }
    }
  }

  void _throwIfStatusError(JbdResponse response, String action) {
    final status = _statusByte(response);
    if (status == JbdConstants.statusError ||
        status == JbdConstants.statusModifyFailed) {
      throw Exception(
        'BMS returned error status 0x${status.toRadixString(16)} while trying to $action',
      );
    }
  }

  Future<JbdResponse> _sendWrite(JbdRequest request) async {
    final response = await transport.send(request);
    await Future<void>.delayed(JbdConstants.writeGap);
    return response;
  }

  Future<BmsParameters> _readParametersFromDevice() async {
    try {
      final registers = await _readViaFa();
      return JbdParameterCodec.parseParameters(registers);
    } catch (_) {
      final registers = await _readViaRegisters();
      return JbdParameterCodec.parseParameters(registers);
    }
  }

  Future<Map<int, int>> _readViaFa() async {
    final registers = <int, int>{};
    const starts = [0, 8, 16, 24, 32, 38];
    const counts = [8, 8, 8, 8, 6, 2];
    for (var i = 0; i < starts.length; i++) {
      final response = await transport.send(
        JbdParameterCodec.readFa(starts[i], counts[i]),
      );
      registers.addAll(JbdParameterCodec.parseFaBlock(response));
    }
    if (!registers.containsKey(0x24) || !registers.containsKey(0x2F)) {
      throw Exception('0xFA parameter read was incomplete');
    }
    return registers;
  }

  Future<Map<int, int>> _readViaRegisters() async {
    await _enterFactoryMode(password: sessionPassword);

    final registers = <int, int>{};
    try {
      for (final address in JbdParameterCodec.readableRegisters) {
        try {
          final response = await transport.send(
            JbdParameterCodec.readRegister(address),
          );
          registers[address] = JbdParameterCodec.parseRegisterValue(
            response,
            address,
          );
        } catch (_) {
          if (address == 0x36 || address == 0x37) {
            continue;
          }
          rethrow;
        }
      }
    } finally {
      if (factoryModeUnlocked) {
        await _exitFactoryMode(save: false);
      }
    }
    return registers;
  }

  Future<ParameterReset> _runResetStep(
    JbdRequest request,
    ParameterResetStep step,
  ) async {
    final response = await transport.send(request);
    return ParameterReset.fromResponse(response, step);
  }

  ParameterResetResult _finishReset(List<ParameterReset> steps, bool success) {
    resetting = false;
    final result = ParameterResetResult(steps: steps, success: success);
    statusMessage = result.summary;
    if (!success) {
      lastError = result.summary;
    }
    notifyListeners();
    return result;
  }

  Future<void> _beginExclusiveUart() async {
    _pollPauseCount++;
    _pollTimer?.cancel();
    _pollTimer = null;
    polling = false;
    final inFlight = _refreshFuture;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {}
    }
    await transport.waitUntilIdle();
  }

  void _endExclusiveUart() {
    if (_pollPauseCount > 0) {
      _pollPauseCount--;
    }
    if (_pollPauseCount == 0 && isConnected) {
      _startPolling();
    }
  }

  void _startPolling() {
    if (_pollPauseCount > 0 || !isConnected) return;
    _pollTimer?.cancel();
    polling = true;
    _pollTimer = Timer.periodic(JbdConstants.pollInterval, (_) {
      if (_pollPauseCount == 0 &&
          !resetting &&
          !loadingParameters &&
          !writingParameters &&
          !calibratingSoc &&
          !clearingPassword &&
          isConnected) {
        refresh();
      }
    });
  }

  Future<void> openPermissionSettings() => permissions.openSettings();

  void _onBleLinkLost() {
    unawaited(_handleBleLinkLost());
  }

  Future<void> _handleBleLinkLost() async {
    if (connectionMode != BmsLinkMode.ble) return;
    if (_handlingLinkLoss || _reconnectInFlight) return;
    _handlingLinkLoss = true;
    try {
      _pollTimer?.cancel();
      _pollTimer = null;
      polling = false;
      await bluetooth.disconnect();
      if (autoReconnectEnabled &&
          !reconnectPaused &&
          hasRememberedBle &&
          connectionMode == BmsLinkMode.ble) {
        reconnecting = true;
        lastError = null;
        statusMessage = 'Out of range — Reconnecting...';
        notifyListeners();
        await widgets?.publishReconnecting(
          info: basicInfo,
          deviceName: deviceName ?? rememberedDeviceName,
        );
        await widgets?.setBleMonitoring(true);
        _scheduleReconnect();
      } else {
        await disconnect();
      }
    } finally {
      _handlingLinkLoss = false;
    }
  }

  void _scheduleReconnect() {
    if (!reconnecting || reconnectPaused || !autoReconnectEnabled) return;
    final index = _reconnectAttempt.clamp(
      0,
      _reconnectBackoffSeconds.length - 1,
    );
    final seconds = _reconnectBackoffSeconds[index];
    _reconnectAttempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      unawaited(tryReconnectNow());
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
  }

  Future<void> _maybePromptBatteryOptimization() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('ph_battery_opt_prompted') == true) return;
    pendingBatteryOptimizationPrompt = true;
    notifyListeners();
  }

  void _setBasicInfo(BasicInfo info) {
    basicInfo = info;
    ahTest.onReading(info);
  }

  @override
  void dispose() {
    ahTest.removeListener(notifyListeners);
    ahTest.dispose();
    _pollTimer?.cancel();
    _reconnectTimer?.cancel();
    bluetooth.onUnexpectedDisconnect = null;
    usb.onDevicesChanged = null;
    usb.onUnplugged = null;
    _scanSub?.cancel();
    _bleLogSub?.cancel();
    _usbLogSub?.cancel();
    _blePacketSub?.cancel();
    _usbPacketSub?.cancel();
    diagnostics.dispose();
    if (!kIsWeb) {
      bluetooth.dispose();
      usb.dispose();
    }
    super.dispose();
  }
}
