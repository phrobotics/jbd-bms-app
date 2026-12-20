import '../models/bms_parameters.dart';
import 'jbd_constants.dart';
import 'jbd_exception.dart';
import 'jbd_frame.dart';

/// Read/write helpers for JBD EEPROM parameters.
class JbdParameterCodec {
  JbdParameterCodec._();

  static const List<int> readableRegisters = [
    0x10,
    0x11,
    0x12,
    0x13,
    0x18,
    0x19,
    0x1A,
    0x1B,
    0x1C,
    0x1D,
    0x1E,
    0x1F,
    0x20,
    0x21,
    0x22,
    0x23,
    0x24,
    0x25,
    0x26,
    0x27,
    0x28,
    0x29,
    0x2A,
    0x2B,
    0x2C,
    0x2D,
    0x2E,
    0x2F,
    0x32,
    0x33,
    0x34,
    0x35,
    0x36,
    0x37,
  ];

  static JbdRequest readRegister(int address) => JbdRequest.read(address);

  static JbdRequest writeRegister(int address, int value) {
    return JbdRequest.write(address, uint16Bytes(value));
  }

  /// 0xFA read: start index (2 bytes) + register count (1 byte).
  static JbdRequest readFa(int startIndex, int count) {
    return JbdRequest.readWithData(JbdConstants.cmdParameters, [
      (startIndex >> 8) & 0xFF,
      startIndex & 0xFF,
      count,
    ]);
  }

  /// 0xFA write: start index (2) + count (1) + N big-endian words.
  static JbdRequest writeFa(int startIndex, List<int> values) {
    final data = <int>[
      (startIndex >> 8) & 0xFF,
      startIndex & 0xFF,
      values.length,
    ];
    for (final value in values) {
      data.addAll(uint16Bytes(value));
    }
    return JbdRequest.write(JbdConstants.cmdParameters, data);
  }

  static int parseRegisterValue(JbdResponse response, int address) {
    if (response.command != address) {
      throw JbdProtocolException(
        'Expected register 0x${address.toRadixString(16)}, '
        'got 0x${response.command.toRadixString(16)}',
      );
    }
    if (!response.isOk) {
      throw JbdStatusException(response.command, response.status);
    }
    if (response.data.length < 2) {
      throw JbdProtocolException(
        'Register 0x${address.toRadixString(16)} returned no value',
      );
    }
    return readUint16(response.data, 0);
  }

  static Map<int, int> parseFaBlock(JbdResponse response) {
    if (response.command != JbdConstants.cmdParameters) {
      throw JbdProtocolException('Expected 0xFA parameter block');
    }
    if (!response.isOk) {
      throw JbdStatusException(response.command, response.status);
    }
    if (response.data.length < 3) {
      throw JbdProtocolException('0xFA payload is too short');
    }
    final start = readUint16(response.data, 0);
    final count = response.data[2];
    final values = <int, int>{};
    for (var i = 0; i < count; i++) {
      final offset = 3 + (i * 2);
      if (offset + 1 >= response.data.length) break;
      values[JbdConstants.eepromBase + start + i] = readUint16(
        response.data,
        offset,
      );
    }
    return values;
  }

  static BmsParameters parseParameters(Map<int, int> registers) {
    return BmsParameters.fromRegisterMap(registers);
  }
}
