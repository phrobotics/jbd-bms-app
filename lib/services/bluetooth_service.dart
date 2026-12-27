import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../protocol/jbd_checksum.dart';
import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';
import '../protocol/uart_debug_entry.dart';
import 'jbd_transport.dart';

class JbdScanDevice {
  const JbdScanDevice({
    required this.device,
    required this.name,
    required this.rssi,
    required this.likelyBms,
  });

  final BluetoothDevice device;
  final String name;
  final int rssi;
  final bool likelyBms;

  String get id => device.remoteId.str;
}

/// BLE transport for the JBD UART V4 protocol.
///
/// The BMS UART runs at [JbdConstants.uartBaudRate] bps. The Bluetooth module
/// exposes that UART as GATT service FF00, notify FF01, write FF02.
class JbdBluetoothService implements JbdTransport {
  JbdBluetoothService();

  final _assembler = JbdFrameAssembler();
  final _responseController = StreamController<JbdResponse>.broadcast();
  final _logController = StreamController<String>.broadcast();
  final _packetController = StreamController<UartDebugEntry>.broadcast();

  BluetoothDevice? _device;
  BluetoothCharacteristic? _writeCharacteristic;
  BluetoothCharacteristic? _notifyCharacteristic;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connectionSub;
  Completer<JbdResponse>? _pending;
  int? _pendingCommand;
  Future<void> _uartQueue = Future<void>.value();
  int _queuedTransactions = 0;
  int _session = 0;
  @override
  String lastTxHex = '';
  @override
  String lastRxHex = '';
  @override
  int? lastRxStatus;

  /// Fired when the GATT link drops without an intentional disconnect.
  void Function()? onUnexpectedDisconnect;

  bool _intentionalDisconnect = true;

  Stream<JbdResponse> get responses => _responseController.stream;
  @override
  Stream<String> get logs => _logController.stream;
  @override
  Stream<UartDebugEntry> get packets => _packetController.stream;
  Stream<BluetoothAdapterState> get adapterState =>
      FlutterBluePlus.adapterState;
  Stream<bool> get isScanning => FlutterBluePlus.isScanning;

  @override
  bool get isConnected => _device?.isConnected ?? false;
  BluetoothDevice? get connectedDevice => _device;
  bool get transactionInProgress => _queuedTransactions > 0;

  /// Completes when every queued UART transaction has finished.
  @override
  Future<void> waitUntilIdle() async {
    while (_queuedTransactions > 0) {
      await _uartQueue;
    }
  }

  /// Drop any partial UART bytes left over from polling or a timed-out frame.
  @override
  void flushRx() {
    _assembler.clear();
    lastRxHex = '';
    lastRxStatus = null;
    _log('Flushed stale UART RX bytes');
  }

  Stream<List<JbdScanDevice>> scan({
    Duration timeout = const Duration(seconds: 12),
  }) {
    FlutterBluePlus.startScan(timeout: timeout);
    return FlutterBluePlus.scanResults.map((results) {
      final devices = results.map(_mapScanResult).toList()
        ..sort((a, b) {
          if (a.likelyBms != b.likelyBms) {
            return a.likelyBms ? -1 : 1;
          }
          return b.rssi.compareTo(a.rssi);
        });
      return devices;
    });
  }

  Future<void> stopScan() => FlutterBluePlus.stopScan();

  BluetoothDevice deviceFromId(String id) => BluetoothDevice.fromId(id);

  Future<JbdScanDevice?> findById(
    String id, {
    Duration timeout = const Duration(seconds: 5),
  }) {
    final needle = id.toLowerCase();
    final compact = id.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toLowerCase();
    return findMatch((device) {
      final deviceId = device.id.toLowerCase();
      if (deviceId == needle) return true;
      final deviceCompact = device.id
          .replaceAll(RegExp(r'[^0-9A-Fa-f]'), '')
          .toLowerCase();
      return compact.length == 12 && deviceCompact == compact;
    }, timeout: timeout);
  }

  Future<JbdScanDevice?> findMatch(
    bool Function(JbdScanDevice device) predicate, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    JbdScanDevice? found;
    await FlutterBluePlus.startScan(timeout: timeout);
    final sub = FlutterBluePlus.scanResults.listen((results) {
      for (final result in results) {
        final mapped = _mapScanResult(result);
        if (predicate(mapped)) {
          found = mapped;
        }
      }
    });
    await Future<void>.delayed(timeout);
    await FlutterBluePlus.stopScan();
    await sub.cancel();
    return found;
  }

  Future<void> connectById(String id, {bool autoConnect = false}) {
    return connect(deviceFromId(id), autoConnect: autoConnect);
  }

  Future<void> connect(
    BluetoothDevice device, {
    bool autoConnect = false,
  }) async {
    await disconnect();
    _intentionalDisconnect = false;
    _log(
      'Connecting to ${device.remoteId.str} at UART ${JbdConstants.uartBaudRate} bps'
      '${autoConnect ? ' (auto-connect)' : ''}',
    );

    if (autoConnect) {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 30),
        autoConnect: true,
        mtu: null,
      );
      if (!device.isConnected) {
        try {
          await device.connectionState
              .firstWhere(
                (state) => state == BluetoothConnectionState.connected,
              )
              .timeout(const Duration(seconds: 20));
        } on TimeoutException {
          await disconnect();
          throw JbdTimeoutException(
            'Timed out waiting for ${device.remoteId.str} to come back in range',
          );
        }
      }
    } else {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 20),
      );
    }

    _device = device;
    _connectionSub = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _log('Device disconnected');
        _failPending(JbdTimeoutException('Bluetooth disconnected'));
        if (!_intentionalDisconnect) {
          onUnexpectedDisconnect?.call();
        }
      }
    });

    final services = await device.discoverServices();
    BluetoothCharacteristic? writeChar;
    BluetoothCharacteristic? notifyChar;

    for (final service in services) {
      for (final characteristic in service.characteristics) {
        final uuid = characteristic.uuid.str.toLowerCase();
        if (_uuidMatches(uuid, JbdConstants.bleWriteUuid, 'ff02')) {
          writeChar = characteristic;
        }
        if (_uuidMatches(uuid, JbdConstants.bleNotifyUuid, 'ff01')) {
          notifyChar = characteristic;
        }
      }
    }

    if (writeChar == null || notifyChar == null) {
      await disconnect();
      throw JbdProtocolException(
        'JBD UART characteristics FF01/FF02 were not found on this device',
      );
    }

    _writeCharacteristic = writeChar;
    _notifyCharacteristic = notifyChar;
    await notifyChar.setNotifyValue(true);
    _notifySub = notifyChar.onValueReceived.listen(_onNotify);
    _log('UART bridge ready (FF00 / FF01 notify / FF02 write)');
  }

  @override
  Future<void> disconnect() async {
    _intentionalDisconnect = true;
    _session++;
    _failPending(JbdTimeoutException('Disconnected'));
    await _notifySub?.cancel();
    await _connectionSub?.cancel();
    _notifySub = null;
    _connectionSub = null;
    _assembler.clear();
    final notifyChar = _notifyCharacteristic;
    _writeCharacteristic = null;
    _notifyCharacteristic = null;
    if (notifyChar != null) {
      try {
        await notifyChar.setNotifyValue(false);
      } catch (_) {}
    }

    final device = _device;
    _device = null;
    if (device != null && device.isConnected) {
      await device.disconnect();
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
      if (session != _session || !isConnected || _writeCharacteristic == null) {
        throw JbdProtocolException('Not connected to a BMS');
      }
      try {
        return await _transact(request, wait);
      } on JbdTimeoutException {
        if (!retryOnTimeout) rethrow;
        // Sleeping JBD boards often ignore the first frame after idle.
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
    final writeChar = _writeCharacteristic!;
    final withoutResponse =
        writeChar.properties.writeWithoutResponse &&
        !writeChar.properties.write;
    await writeChar.write(bytes, withoutResponse: withoutResponse);

    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      throw JbdTimeoutException(
        'Timed out waiting for 0x${request.command.toRadixString(16)}. TX $txHex RX ${lastRxHex.isEmpty ? '--' : lastRxHex}',
      );
    } finally {
      if (identical(_pending, completer)) {
        _pending = null;
        _pendingCommand = null;
      }
    }
  }

  void _onNotify(List<int> value) {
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
  void logStep(String message) {
    _log(message);
    _emitPacket(UartDebugEntry(label: 'STEP', hex: message));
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

  JbdScanDevice _mapScanResult(ScanResult result) {
    final advertised = result.advertisementData.advName;
    final platform = result.device.platformName;
    final name = advertised.isNotEmpty
        ? advertised
        : (platform.isNotEmpty ? platform : result.device.remoteId.str);
    return JbdScanDevice(
      device: result.device,
      name: name,
      rssi: result.rssi,
      likelyBms: _looksLikeBms(name, result),
    );
  }

  bool _looksLikeBms(String name, ScanResult result) {
    final upper = name.toUpperCase();
    const tokens = [
      'JBD',
      'XIAOXIANG',
      'XIAOX',
      'JIABAIDA',
      'OVERKILL',
      'LLT',
      'SP1',
      'SP0',
    ];
    if (tokens.any(upper.contains)) {
      return true;
    }
    return result.advertisementData.serviceUuids.any((uuid) {
      final value = uuid.str.toLowerCase();
      return value.contains('ff00');
    });
  }

  bool _uuidMatches(String actual, String full, String shortId) {
    return actual == full || actual == shortId || actual.endsWith(shortId);
  }

  void _log(String message) {
    if (!_logController.isClosed) {
      _logController.add(message);
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _responseController.close();
    await _logController.close();
    await _packetController.close();
  }
}
