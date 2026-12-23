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
  bool permissionNeeded = false;
  String? connectedName;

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
    _usbSub ??= UsbSerial.usbEventStream?.listen((event) {
      if (event.event == UsbEvent.ACTION_USB_DETACHED) {
        _log('USB device detached');
        unawaited(_handleUnplug());
      } else if (event.event == UsbEvent.ACTION_USB_ATTACHED) {
        _log('USB device attached');
      }
    });
  }

  Future<List<JbdUsbDeviceInfo>> listDevices() async {
    if (!isSupported) return const [];
    try {
      final devices = await UsbSerial.listDevices();
      return [
        for (final device in devices)
          JbdUsbDeviceInfo(
            deviceId: device.deviceId ?? -1,
            name: _deviceName(device),
            vid: device.vid ?? 0,
            pid: device.pid ?? 0,
          ),
      ];
    } catch (error) {
      _log('USB list failed: $error');
      return const [];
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
    if (devices.isEmpty) {
      throw JbdProtocolException(
        'No USB-to-UART adapter found. Plug in a CH340, CP2102, FTDI, or PL2303 cable.',
      );
    }

    final device = deviceId == null
        ? devices.first
        : devices.firstWhere(
            (item) => item.deviceId == deviceId,
            orElse: () => devices.first,
          );

    _log(
      'Opening ${_deviceName(device)} at UART ${JbdConstants.uartBaudRate} bps 8N1',
    );

    UsbPort? port;
    try {
      port = await device.create().timeout(
        JbdConstants.usbConnectTimeout,
        onTimeout: () => throw JbdTimeoutException(
          'Timed out waiting for USB permission or adapter open',
        ),
      );
    } catch (error) {
      permissionNeeded = true;
      throw JbdProtocolException(
        'USB permission needed or adapter could not be opened: $error',
      );
    }

    if (port == null) {
      permissionNeeded = true;
      throw JbdProtocolException(
        'USB permission needed. Allow PH B Pack to access the USB-to-UART adapter.',
      );
    }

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

    _device = device;
    _port = port;
    connectedName = _deviceName(device);
    _rxSub = port.inputStream?.listen(
      _onBytes,
      onError: (Object error) {
        _log('USB RX error: $error');
        _failPending(JbdProtocolException('USB serial read failed: $error'));
      },
      onDone: () {
        _log('USB serial stream closed');
        unawaited(_handleUnplug());
      },
    );
    _log('USB UART ready (${connectedName ?? 'adapter'} / 9600 8N1)');
  }

  @override
  Future<void> disconnect() async {
    _session++;
    _failPending(JbdTimeoutException('USB disconnected'));
    await _rxSub?.cancel();
    _rxSub = null;
    _assembler.clear();
    final port = _port;
    _port = null;
    _device = null;
    connectedName = null;
    if (port != null) {
      try {
        await port.close();
      } catch (_) {}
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
        _log('No reply, retrying ${request.hex}');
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
    _log('TX $txHex');
    _emitPacket(UartDebugEntry(label: 'TX', hex: txHex));

    try {
      await _port!.write(bytes);
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      throw JbdTimeoutException(
        'No UART response for 0x${request.command.toRadixString(16)}. TX $txHex RX ${lastRxHex.isEmpty ? '--' : lastRxHex}',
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
    _log('Flushed stale UART RX bytes');
  }

  @override
  void logStep(String message) {
    _log(message);
    _emitPacket(UartDebugEntry(label: 'STEP', hex: message));
  }

  Future<void> _handleUnplug() async {
    if (_port == null && _device == null) return;
    _failPending(JbdTimeoutException('USB cable unplugged'));
    await disconnect();
    _log('USB-to-UART cable unplugged');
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

  String _deviceName(UsbDevice device) {
    final product = device.productName?.trim() ?? '';
    if (product.isNotEmpty) return product;
    final manufacturer = device.manufacturerName?.trim() ?? '';
    if (manufacturer.isNotEmpty) return manufacturer;
    return 'USB UART ${device.vid ?? 0}:${device.pid ?? 0}';
  }

  void _log(String message) {
    if (!_logController.isClosed) {
      _logController.add(message);
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _usbSub?.cancel();
    await _responseController.close();
    await _logController.close();
    await _packetController.close();
  }
}
