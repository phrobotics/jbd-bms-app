import 'dart:typed_data';

import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';

/// Parsed payload of UART V4 command 0x04 (cell voltages in millivolts).
class CellVoltages {
  const CellVoltages(this.millivolts);

  final List<int> millivolts;

  int get cellCount => millivolts.length;

  double voltageAt(int index) => millivolts[index] / 1000.0;

  int get minMv =>
      millivolts.isEmpty ? 0 : millivolts.reduce((a, b) => a < b ? a : b);

  int get maxMv =>
      millivolts.isEmpty ? 0 : millivolts.reduce((a, b) => a > b ? a : b);

  int get deltaMv => maxMv - minMv;

  double get averageV {
    if (millivolts.isEmpty) return 0;
    final sum = millivolts.fold<int>(0, (total, value) => total + value);
    return sum / millivolts.length / 1000.0;
  }

  CellVoltages limitedTo(int count) {
    if (count <= 0 || count >= millivolts.length) {
      return this;
    }
    return CellVoltages(millivolts.take(count).toList());
  }

  factory CellVoltages.fromResponse(JbdResponse response) {
    if (response.command != JbdConstants.cmdCellVoltages) {
      throw JbdProtocolException(
        'Expected 0x04 cell voltages, got 0x${response.command.toRadixString(16)}',
      );
    }
    if (!response.isOk) {
      throw JbdStatusException(response.command, response.status);
    }
    return CellVoltages.fromBytes(response.data);
  }

  factory CellVoltages.fromBytes(Uint8List data) {
    if (data.length.isOdd) {
      throw JbdProtocolException(
        'Cell voltage payload length must be even, got ${data.length}',
      );
    }
    final values = <int>[];
    for (var offset = 0; offset < data.length; offset += 2) {
      values.add(readUint16(data, offset));
    }
    return CellVoltages(values);
  }
}
