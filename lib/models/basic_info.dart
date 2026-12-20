import 'dart:typed_data';

import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';
import 'protection_status.dart';

/// Parsed payload of UART V4 command 0x03 (basic information and status).
class BasicInfo {
  const BasicInfo({
    required this.packVoltageV,
    required this.currentA,
    required this.residualCapacityAh,
    required this.nominalCapacityAh,
    required this.cycles,
    required this.manufactureDate,
    required this.balanceBits,
    required this.protection,
    required this.softwareVersion,
    required this.socPercent,
    required this.chargeMosOn,
    required this.dischargeMosOn,
    required this.cellCount,
    required this.temperaturesC,
  });

  final double packVoltageV;
  final double currentA;
  final double residualCapacityAh;
  final double nominalCapacityAh;
  final int cycles;
  final DateTime? manufactureDate;
  final int balanceBits;
  final ProtectionStatus protection;
  final String softwareVersion;
  final int socPercent;
  final bool chargeMosOn;
  final bool dischargeMosOn;
  final int cellCount;
  final List<double> temperaturesC;

  bool get isCharging => currentA > 0.05;
  bool get isDischarging => currentA < -0.05;

  bool isBalancing(int cellIndex) => (balanceBits & (1 << cellIndex)) != 0;

  factory BasicInfo.fromResponse(JbdResponse response) {
    if (response.command != JbdConstants.cmdBasicInfo) {
      throw JbdProtocolException(
        'Expected 0x03 basic info, got 0x${response.command.toRadixString(16)}',
      );
    }
    if (!response.isOk) {
      throw JbdStatusException(response.command, response.status);
    }
    return BasicInfo.fromBytes(response.data);
  }

  factory BasicInfo.fromBytes(Uint8List data) {
    if (data.length < 23) {
      throw JbdProtocolException(
        'Basic info payload is too short (${data.length} bytes)',
      );
    }

    final ntcCount = data[22];
    final expected = 23 + (ntcCount * 2);
    if (data.length < expected) {
      throw JbdProtocolException(
        'Basic info payload missing NTC values '
        '(need $expected bytes, got ${data.length})',
      );
    }

    final dateRaw = readUint16(data, 10);
    final day = dateRaw & 0x1F;
    final month = (dateRaw >> 5) & 0x0F;
    final year = 2000 + (dateRaw >> 9);
    DateTime? manufactureDate;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      manufactureDate = DateTime(year, month, day);
    }

    final balanceLow = readUint16(data, 12);
    final balanceHigh = readUint16(data, 14);
    final versionByte = data[18];
    final fet = data[20];

    final temperatures = <double>[];
    for (var i = 0; i < ntcCount; i++) {
      final raw = readUint16(data, 23 + (i * 2));
      temperatures.add((raw - 2731) / 10.0);
    }

    return BasicInfo(
      packVoltageV: readUint16(data, 0) / 100.0,
      currentA: readInt16(data, 2) / 100.0,
      residualCapacityAh: readUint16(data, 4) / 100.0,
      nominalCapacityAh: readUint16(data, 6) / 100.0,
      cycles: readUint16(data, 8),
      manufactureDate: manufactureDate,
      balanceBits: balanceLow | (balanceHigh << 16),
      protection: ProtectionStatus(readUint16(data, 16)),
      softwareVersion: '${versionByte >> 4}.${versionByte & 0x0F}',
      socPercent: data[19],
      chargeMosOn: (fet & 0x01) != 0,
      dischargeMosOn: (fet & 0x02) != 0,
      cellCount: data[21],
      temperaturesC: temperatures,
    );
  }
}
