import 'dart:typed_data';

import 'jbd_checksum.dart';
import 'jbd_constants.dart';
import 'jbd_exception.dart';

/// Host request: DD A5/5A [cmd] [len] [data...] [ck_hi] [ck_lo] 77
class JbdRequest {
  JbdRequest({
    required this.mode,
    required this.command,
    List<int> data = const [],
  }) : data = Uint8List.fromList(data);

  factory JbdRequest.read(int command) {
    return JbdRequest(mode: JbdConstants.modeRead, command: command);
  }

  factory JbdRequest.readWithData(int command, List<int> data) {
    return JbdRequest(
      mode: JbdConstants.modeRead,
      command: command,
      data: data,
    );
  }

  factory JbdRequest.write(int command, List<int> data) {
    return JbdRequest(
      mode: JbdConstants.modeWrite,
      command: command,
      data: data,
    );
  }

  final int mode;
  final int command;
  final Uint8List data;

  int get length => data.length;

  int get checksum =>
      jbdRequestChecksum(command: command, length: length, data: data);

  Uint8List toBytes() {
    final checksumValue = checksum;
    return Uint8List.fromList([
      JbdConstants.startByte,
      mode,
      command,
      length,
      ...data,
      (checksumValue >> 8) & 0xFF,
      checksumValue & 0xFF,
      JbdConstants.stopByte,
    ]);
  }

  String get hex => toHex(toBytes());
}

/// BMS response: DD [cmd] [status] [len] [data...] [ck_hi] [ck_lo] 77
class JbdResponse {
  JbdResponse({
    required this.command,
    required this.status,
    required this.data,
    required this.checksum,
    required this.raw,
  });

  final int command;
  final int status;
  final Uint8List data;
  final int checksum;
  final Uint8List raw;

  bool get isOk => status == JbdConstants.statusOk;

  int get length => data.length;

  String get hex => toHex(raw);

  static JbdResponse parse(List<int> bytes) {
    if (bytes.length < 7) {
      throw JbdProtocolException('Frame is shorter than 7 bytes', bytes: bytes);
    }
    if (bytes.first != JbdConstants.startByte) {
      throw JbdProtocolException('Missing 0xDD start byte', bytes: bytes);
    }
    if (bytes.last != JbdConstants.stopByte) {
      throw JbdProtocolException('Missing 0x77 stop byte', bytes: bytes);
    }

    final command = bytes[1];
    final status = bytes[2];
    final length = bytes[3];
    final expectedLength = 7 + length;
    if (bytes.length != expectedLength) {
      throw JbdProtocolException(
        'Length byte $length does not match frame size ${bytes.length}',
        bytes: bytes,
      );
    }

    final data = Uint8List.fromList(bytes.sublist(4, 4 + length));
    final checksum = (bytes[4 + length] << 8) | bytes[5 + length];
    final expected = jbdResponseChecksum(
      status: status,
      length: length,
      data: data,
    );
    if (checksum != expected) {
      throw JbdProtocolException(
        'Checksum mismatch: got 0x${checksum.toRadixString(16)}, '
        'expected 0x${expected.toRadixString(16)}',
        bytes: bytes,
      );
    }

    return JbdResponse(
      command: command,
      status: status,
      data: data,
      checksum: checksum,
      raw: Uint8List.fromList(bytes),
    );
  }
}

/// Reassembles UART frames that arrive split across BLE notifications.
class JbdFrameAssembler {
  final List<int> _buffer = <int>[];

  List<JbdResponse> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final frames = <JbdResponse>[];

    while (true) {
      final start = _buffer.indexOf(JbdConstants.startByte);
      if (start < 0) {
        _buffer.clear();
        break;
      }
      if (start > 0) {
        _buffer.removeRange(0, start);
      }
      if (_buffer.length < 4) {
        break;
      }

      final length = _buffer[3];
      final total = 7 + length;
      if (_buffer.length < total) {
        break;
      }
      if (_buffer[total - 1] != JbdConstants.stopByte) {
        _buffer.removeAt(0);
        continue;
      }

      final raw = _buffer.sublist(0, total);
      try {
        frames.add(JbdResponse.parse(raw));
        _buffer.removeRange(0, total);
      } on JbdProtocolException {
        // Drop a corrupt candidate and keep scanning for the next 0xDD.
        _buffer.removeAt(0);
      }
    }

    return frames;
  }

  void clear() => _buffer.clear();
}

int readUint16(List<int> data, int offset) {
  return ((data[offset] & 0xFF) << 8) | (data[offset + 1] & 0xFF);
}

int readInt16(List<int> data, int offset) {
  final value = readUint16(data, offset);
  return value >= 0x8000 ? value - 0x10000 : value;
}

List<int> uint16Bytes(int value) {
  return [(value >> 8) & 0xFF, value & 0xFF];
}

int celsiusToJbdTemp(double celsius) => (2731 + (celsius * 10)).round();

double jbdTempToCelsius(int raw) => (raw - 2731) / 10.0;
