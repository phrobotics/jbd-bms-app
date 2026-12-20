import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../protocol/jbd_checksum.dart';
import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';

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
class JbdBluetoothService {
  JbdBluetoothService();

  final _assembler = JbdFrameAssembler();
  final _responseController = StreamController<JbdResponse>.broadcast();
  final _logController = StreamController<String>.broadcast();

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

  Stream<JbdResponse> get responses => _responseController.stream;
  Stream<String> get logs => _logController.stream;
  Stream<BluetoothAdapterState> get adapterState =>
      FlutterBluePlus.adapterState;
  Stream<bool> get isScanning => FlutterBluePlus.isScanning;

  bool get isConnected => _device?.isConnected ?? false;
  BluetoothDevice? get connectedDevice => _device;
  bool get transactionInProgress => _queuedTransactions > 0;

  /// Completes when every queued UART transaction has finished.
  Future<void> waitUntilIdle() async {
    while (_queuedTransactions > 0) {
      await _uartQueue;
    }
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

  Future<void> connect(BluetoothDevice device) async {
    await disconnect();
    _log(
      'Connecting to ${device.remoteId.str} at UART ${JbdConstants.uartBaudRate} bps',
    );

    await device.connect(
      license: License.nonprofit,
      timeout: const Duration(seconds: 20),
    );

    _device = device;
    _connectionSub = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _log('Device disconnected');
        _failPending(JbdTimeoutException('Bluetooth disconnected'));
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

  Future<void> disconnect() async {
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

  Future<JbdResponse> send(
    JbdRequest request, {
    Duration timeout = JbdConstants.responseTimeout,
    bool retryOnTimeout = true,
  }) {
    final session = _session;
    return _enqueue(() async {
      if (session != _session || !isConnected || _writeCharacteristic == null) {
        throw JbdProtocolException('Not connected to a BMS');
      }
      try {
        return await _transact(request, timeout);
      } on JbdTimeoutException {
        if (!retryOnTimeout) rethrow;
        // Sleeping JBD boards often ignore the first frame after idle.
        _log('No reply, retrying ${request.hex}');
        return await _transact(request, timeout);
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
    _log('TX ${toHex(bytes)}');
    final writeChar = _writeCharacteristic!;
    final withoutResponse =
        writeChar.properties.writeWithoutResponse &&
        !writeChar.properties.write;
    await writeChar.write(bytes, withoutResponse: withoutResponse);

    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      throw JbdTimeoutException(
        'Timed out waiting for 0x${request.command.toRadixString(16)}',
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
    _log('RX ${toHex(value)}');
    try {
      final frames = _assembler.add(value);
      for (final frame in frames) {
        _responseController.add(frame);
        final pending = _pending;
        if (pending != null &&
            !pending.isCompleted &&
            frame.command == _pendingCommand) {
          pending.complete(frame);
        }
      }
    } catch (error) {
      _log('Parse error: $error');
      _failPending(error);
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

  Future<void> dispose() async {
    await disconnect();
    await _responseController.close();
    await _logController.close();
  }
}
