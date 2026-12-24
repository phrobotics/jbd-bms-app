import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:usb_serial/usb_serial.dart';

import '../protocol/jbd_checksum.dart';
import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';
import '../protocol/uart_debug_entry.dart';
import 'jbd_transport.dart';

class JbdUsbDeviceInfo {
  const JbdUsbDeviceInfo({
    required this.deviceId,
    required this.name,
    required this.vid,
    required this.pid,
  });

  final int deviceId;
  final String name;
  final int vid;
  final int pid;

  String get idLabel =>
      'VID ${vid.toRadixString(16).padLeft(4, '0').toUpperCase()}  '
      'PID ${pid.toRadixString(16).padLeft(4, '0').toUpperCase()}';
}

/// USB-OTG serial transport for JBD UART V4 at 9600 8N1.
class JbdUsbSerialService implements JbdTransport {
  JbdUsbSerialService();

  static const _serialVendorIds = <int>{
    0x1A86, // WCH CH340 / CH341
    0x10C4, // Silicon Labs CP2102 / CP210x
    0x0403, // FTDI
    0x067B, // Prolific PL2303
  };

  final _assembler = JbdFrameAssembler();
  final _responseController = StreamController<JbdResponse>.broadcast();
  final _logController = StreamController<String>.broadcast();
  final _packetController = StreamController<UartDebugEntry>.broadcast();

  UsbPort? _port;
  UsbDevice? _device;
  StreamSubscription<Uint8List>? _rxSub;
  StreamSubscription<UsbEvent>? _usbSub;
  Completer<JbdResponse>? _pending;
  int? _pendingCommand;
  Future<void> _uartQueue = Future<void>.value();
  int _queuedTransactions = 0;
  int _session = 0;
  int _rxByteCount = 0;
  bool permissionNeeded = false;
  String? connectedName;

  void Function()? onDevicesChanged;
  void Function()? onUnplugged;

  @override
  String lastTxHex = '';
  @override
  String lastRxHex = '';
  @override
  int? lastRxStatus;

  Stream<JbdResponse> get responses => _responseController.stream;
  @override
  Stream<String> get logs => _logController.stream;
  @override
  Stream<UartDebugEntry> get packets => _packetController.stream;

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  @override
  bool get isConnected => _port != null;

  Future<void> startWatching() async {
    if (!isSupported) return;
    _usbSub ??= UsbSerial.usbEventStream?.listen(
      (event) {
        if (event.event == UsbEvent.ACTION_USB_DETACHED) {
          _event('USB device detached');
          final detachedId = event.device?.deviceId;
          if (_device != null &&
              detachedId != null &&
              detachedId != _device!.deviceId) {
            onDevicesChanged?.call();
            return;
          }
          unawaited(_handleUnplug());
        } else if (event.event == UsbEvent.ACTION_USB_ATTACHED) {
          _event('USB device attached');
          onDevicesChanged?.call();
        }
      },
      onError: (Object error) {
        _event('USB event stream error: $error');
      },
    );
  }

  Future<List<JbdUsbDeviceInfo>> listDevices() async {
    if (!isSupported) return const [];
    try {
      final devices = await UsbSerial.listDevices();
      return [
        for (final device in devices)
          if (_isSerialAdapter(device))
            JbdUsbDeviceInfo(
              deviceId: device.deviceId ?? -1,
              name: _deviceName(device),
              vid: device.vid ?? 0,
              pid: device.pid ?? 0,
            ),
      ];
    } catch (error) {
      _event('USB list failed: $error');
      return const [];
    }
  }

  /// Shows the Android USB permission dialog for a plugged-in adapter.
  Future<bool> requestPermission({int? deviceId}) async {
    if (!isSupported) return false;
    permissionNeeded = false;
    final devices = await UsbSerial.listDevices();
    final serial = [
      for (final device in devices)
        if (_isSerialAdapter(device)) device,
    ];
    if (serial.isEmpty) return false;

    final device = deviceId == null
        ? serial.first
        : serial.firstWhere(
            (item) => item.deviceId == deviceId,
            orElse: () => serial.first,
          );

    _event('Requesting USB permission for ${_deviceName(device)}');
    try {
      final port = await device
          .create(_driverType(device))
          .timeout(JbdConstants.usbPermissionTimeout);
      if (port == null) {
        permissionNeeded = true;
        _event('USB permission denied or adapter could not be opened');
        return false;
      }
      try {
        await port.close();
      } catch (_) {}
      _event('USB permission granted for ${_deviceName(device)}');
      return true;
    } catch (error) {
      permissionNeeded = _looksLikePermissionError(error);
      _event(
        permissionNeeded
            ? 'USB permission denied: $error'
            : 'USB permission request failed: $error',
      );
      return false;
    }
  }

  Future<void> connect({int? deviceId}) async {
    if (!isSupported) {
      throw JbdProtocolException(
        'USB-OTG serial is available on Android phones with a USB host port',
      );
    }

    await disconnect();
    permissionNeeded = false;
    await startWatching();

    final devices = await UsbSerial.listDevices().timeout(
      JbdConstants.usbConnectTimeout,
      onTimeout: () => throw JbdTimeoutException(
        'Timed out looking for a USB-to-UART adapter',
      ),
    );
    final serial = [
      for (final device in devices)
        if (_isSerialAdapter(device)) device,
    ];
    if (serial.isEmpty) {
      throw JbdProtocolException(
        'No USB-to-UART adapter found. Plug in a CH340, CP2102, FTDI, or PL2303 cable.',
      );
    }

    final device = deviceId == null
        ? serial.first
        : serial.firstWhere(
            (item) => item.deviceId == deviceId,
            orElse: () => serial.first,
          );

    _event(
      'Opening ${_deviceName(device)} VID ${device.vid?.toRadixString(16)} PID ${device.pid?.toRadixString(16)} at UART ${JbdConstants.uartBaudRate} bps 8N1',
    );

    UsbPort? port;
    try {
      port = await device
          .create(_driverType(device))
          .timeout(
            JbdConstants.usbPermissionTimeout,
            onTimeout: () => throw JbdTimeoutException(
              'Timed out waiting for USB permission. Allow PH B Pack to access the USB-to-UART adapter.',
            ),
          );
    } catch (error) {
      permissionNeeded = _looksLikePermissionError(error);
      throw JbdProtocolException(
        permissionNeeded
            ? 'USB permission denied. Allow PH B Pack to access the USB-to-UART adapter, then tap Connect USB again.'
            : 'USB adapter could not be opened: $error',
      );
    }

    if (port == null) {
      permissionNeeded = true;
      throw JbdProtocolException(
        'USB permission needed. Allow PH B Pack to access the USB-to-UART adapter.',
      );
    }

    // usb_serial defaults to 115200 until parameters are set. Apply 9600 8N1
    // and assert DTR/RTS before open so the first bytes leave at JBD baud.
    await port.setPortParameters(
      JbdConstants.uartBaudRate,
      UsbPort.DATABITS_8,
      UsbPort.STOPBITS_1,
      UsbPort.PARITY_NONE,
    );
    await port.setFlowControl(UsbPort.FLOW_CONTROL_OFF);
    await port.setDTR(true);
    await port.setRTS(true);

    final opened = await port.open().timeout(
      JbdConstants.usbConnectTimeout,
      onTimeout: () =>
          throw JbdTimeoutException('Timed out opening the USB serial port'),
    );
    if (!opened) {
      permissionNeeded = true;
      await port.close();
      throw JbdProtocolException('Could not open the USB serial port');
    }

    await port.setPortParameters(
      JbdConstants.uartBaudRate,
      UsbPort.DATABITS_8,
      UsbPort.STOPBITS_1,
      UsbPort.PARITY_NONE,
    );
    await port.setFlowControl(UsbPort.FLOW_CONTROL_OFF);
    await port.setDTR(true);
    await port.setRTS(true);

    _device = device;
    _port = port;
    connectedName = _deviceName(device);
    _rxByteCount = 0;
    final input = port.inputStream;
    if (input == null) {
      await disconnect();
      throw JbdProtocolException('USB serial RX stream is unavailable');
    }
    // Listen before the settle delay so a fast BMS reply is not missed.
    _rxSub = input.listen(
      _onBytes,
      onError: (Object error) {
        _event('USB RX error: $error');
        _failPending(JbdProtocolException('USB serial read failed: $error'));
      },
      onDone: () {
        _event('USB serial stream closed');
        unawaited(_handleUnplug());
      },
    );
    _event(
      'USB UART port opened (${connectedName ?? 'adapter'} / ${JbdConstants.uartBaudRate} 8N1, DTR/RTS on)',
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    flushRx();
  }

  @override
  Future<void> disconnect() async {
    _session++;
    _failPending(JbdTimeoutException('USB disconnected'));
    await _rxSub?.cancel();
    _rxSub = null;
    _assembler.clear();
    final port = _port;
    final wasOpen = port != null;
    _port = null;
    _device = null;
    connectedName = null;
    if (port != null) {
      try {
        await port.close();
      } catch (_) {}
    }
    if (wasOpen) {
      _event('USB UART port closed');
    }
  }

  @override
  Future<JbdResponse> send(
    JbdRequest request, {
    Duration? timeout,
    bool retryOnTimeout = true,
  }) {
    final wait = timeout ?? JbdConstants.responseTimeout;
    final session = _session;
    return _enqueue(() async {
      if (session != _session || !isConnected || _port == null) {
        throw JbdProtocolException('Not connected to a USB BMS');
      }
      try {
        return await _transact(request, wait);
      } on JbdTimeoutException {
        if (!retryOnTimeout) rethrow;
        _event('No reply, retrying ${request.hex}');
        return await _transact(request, wait);
      }
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final previous = _uartQueue;
    final done = Completer<void>();
    _uartQueue = done.future;
    _queuedTransactions++;
    return previous.then((_) => action()).whenComplete(() {
      _queuedTransactions--;
      if (!done.isCompleted) {
        done.complete();
      }
    });
  }

  Future<JbdResponse> _transact(JbdRequest request, Duration timeout) async {
    final completer = Completer<JbdResponse>();
    _pending = completer;
    _pendingCommand = request.command;

    final bytes = request.toBytes();
    final txHex = toHex(bytes);
    lastTxHex = txHex;
    lastRxHex = '';
    lastRxStatus = null;
    _rxByteCount = 0;
    _log('TX $txHex');
    _emitPacket(UartDebugEntry(label: 'TX', hex: txHex));

    try {
      await _port!.write(bytes);
      _event('USB TX flushed ${bytes.length} bytes');
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      final hint = _rxByteCount == 0
          ? ' ${JbdConstants.usbNoRxHint}'
          : '';
      throw JbdTimeoutException(
        'No UART response for 0x${request.command.toRadixString(16)}. TX $txHex RX ${lastRxHex.isEmpty ? '--' : lastRxHex}.$hint',
      );
    } catch (error) {
      if (error is JbdTimeoutException || error is JbdProtocolException) {
        rethrow;
      }
      throw JbdProtocolException('USB write failed: $error');
    } finally {
      if (identical(_pending, completer)) {
        _pending = null;
        _pendingCommand = null;
      }
    }
  }

  void _onBytes(Uint8List value) {
    if (value.isEmpty) return;
    _rxByteCount += value.length;
    final rxHex = toHex(value);
    lastRxHex = rxHex;
    if (value.length >= 3 && value.first == JbdConstants.startByte) {
      lastRxStatus = value[2];
    }
    _log('RX $rxHex');
    try {
      final frames = _assembler.add(value);
      var errorStatus = _rawStatusIsError(value);
      for (final frame in frames) {
        lastRxHex = frame.hex;
        lastRxStatus = frame.status;
        _responseController.add(frame);
        if (frame.status == JbdConstants.statusError ||
            frame.status == JbdConstants.statusModifyFailed) {
          errorStatus = true;
          _log(
            'RX ERROR 0x${frame.status.toRadixString(16).padLeft(2, '0')} ${frame.hex}',
          );
        }
        final pending = _pending;
        if (pending != null &&
            !pending.isCompleted &&
            frame.command == _pendingCommand) {
          pending.complete(frame);
        }
      }
      _emitPacket(
        UartDebugEntry(label: 'RX', hex: rxHex, errorStatus: errorStatus),
      );
    } catch (error) {
      _log('Parse error: $error');
      _emitPacket(UartDebugEntry(label: 'RX', hex: rxHex, errorStatus: true));
      _failPending(
        error is JbdProtocolException
            ? error
            : JbdProtocolException('$error', bytes: value),
      );
    }
  }

  bool _rawStatusIsError(List<int> value) {
    return value.length >= 3 &&
        value.first == JbdConstants.startByte &&
        (value[2] == JbdConstants.statusError ||
            value[2] == JbdConstants.statusModifyFailed);
  }

  @override
  Future<void> waitUntilIdle() async {
    while (_queuedTransactions > 0) {
      await _uartQueue;
    }
  }

  @override
  void flushRx() {
    _assembler.clear();
    lastRxHex = '';
    lastRxStatus = null;
    _rxByteCount = 0;
    _event('Flushed stale UART RX bytes');
  }

  @override
  void logStep(String message) {
    _event(message);
  }

  Future<void> _handleUnplug() async {
    if (_port == null && _device == null) {
      onDevicesChanged?.call();
      return;
    }
    _failPending(JbdTimeoutException('USB cable unplugged'));
    await disconnect();
    _event('USB-to-UART cable unplugged');
    onUnplugged?.call();
    onDevicesChanged?.call();
  }

  void _emitPacket(UartDebugEntry entry) {
    if (!_packetController.isClosed) {
      _packetController.add(entry);
    }
  }

  void _failPending(Object error) {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(error);
    }
    _pending = null;
    _pendingCommand = null;
  }

  bool _isSerialAdapter(UsbDevice device) {
    final vid = device.vid ?? 0;
    if (_serialVendorIds.contains(vid)) return true;
    final label =
        '${device.productName ?? ''} ${device.manufacturerName ?? ''}'
            .toUpperCase();
    const tokens = [
      'CH340',
      'CH341',
      'CP210',
      'FTDI',
      'FT232',
      'PL2303',
      'USB-SERIAL',
      'USB SERIAL',
      'UART',
    ];
    return tokens.any(label.contains);
  }

  String _driverType(UsbDevice device) {
    switch (device.vid ?? 0) {
      case 0x1A86:
        return UsbSerial.CH34x;
      case 0x10C4:
        return UsbSerial.CP210x;
      case 0x0403:
        return UsbSerial.FTDI;
      case 0x067B:
        return UsbSerial.PL2303;
      default:
        return '';
    }
  }

  bool _looksLikePermissionError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('permission') || text.contains('denied');
  }

  String _deviceName(UsbDevice device) {
    final product = device.productName?.trim() ?? '';
    if (product.isNotEmpty) return product;
    final manufacturer = device.manufacturerName?.trim() ?? '';
    if (manufacturer.isNotEmpty) return manufacturer;
    return 'USB UART ${device.vid ?? 0}:${device.pid ?? 0}';
  }

  void _event(String message) {
    _log(message);
    _emitPacket(UartDebugEntry(label: 'STEP', hex: message));
  }

  void _log(String message) {
    if (!_logController.isClosed) {
      _logController.add('${_stamp()} $message');
    }
  }

  String _stamp() {
    final time = DateTime.now();
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    final ms = time.millisecond.toString().padLeft(3, '0');
    return '$hh:$mm:$ss.$ms';
  }

  @override
  Future<void> dispose() async {
    onDevicesChanged = null;
    onUnplugged = null;
    await disconnect();
    await _usbSub?.cancel();
    await _responseController.close();
    await _logController.close();
    await _packetController.close();
  }
}
