import 'package:flutter/foundation.dart';

enum DiagnosticStage { enterFactory, writeReg, exitFactory, unlockPassword }

extension DiagnosticStageLabel on DiagnosticStage {
  String get code {
    switch (this) {
      case DiagnosticStage.enterFactory:
        return 'ENTER_FACTORY';
      case DiagnosticStage.writeReg:
        return 'WRITE_REG';
      case DiagnosticStage.exitFactory:
        return 'EXIT_FACTORY';
      case DiagnosticStage.unlockPassword:
        return 'UNLOCK_PASSWORD';
    }
  }
}

class BatterySnapshot {
  const BatterySnapshot({
    required this.cellMillivolts,
    required this.temperaturesC,
    required this.protectionBits,
    required this.protectionLabels,
  });

  final List<int> cellMillivolts;
  final List<double> temperaturesC;
  final int protectionBits;
  final List<String> protectionLabels;

  String toReadableText() {
    final cells = cellMillivolts.isEmpty
        ? '--'
        : cellMillivolts.map((mv) => '${mv}mV').join(', ');
    final temps = temperaturesC.isEmpty
        ? '--'
        : temperaturesC
              .map((value) => '${value.toStringAsFixed(1)}C')
              .join(', ');
    final flags = protectionLabels.isEmpty
        ? 'none'
        : protectionLabels.join(', ');
    return 'Cells: $cells\nTemps: $temps\nProtection: 0x${protectionBits.toRadixString(16).padLeft(4, '0')} ($flags)';
  }
}

class DiagnosticEntry {
  const DiagnosticEntry({
    required this.timestamp,
    required this.stage,
    required this.txHex,
    required this.rxHex,
    required this.errorCode,
    required this.message,
    required this.snapshot,
  });

  final DateTime timestamp;
  final DiagnosticStage stage;
  final String txHex;
  final String rxHex;
  final String errorCode;
  final String message;
  final BatterySnapshot snapshot;

  String toReadableText() {
    return [
      timestamp.toIso8601String(),
      'Stage: ${stage.code}',
      'TX: ${txHex.isEmpty ? '--' : txHex}',
      'RX: ${rxHex.isEmpty ? '--' : rxHex}',
      'Error: $errorCode',
      'Message: $message',
      snapshot.toReadableText(),
    ].join('\n');
  }
}

/// Records factory-mode, write, timeout, checksum, and 0x80 events.
/// Background 0x03 / 0x04 polling is excluded.
class DiagnosticReportStore extends ChangeNotifier {
  final List<DiagnosticEntry> entries = [];

  DiagnosticEntry? get latest => entries.isEmpty ? null : entries.first;

  void add(DiagnosticEntry entry) {
    entries.insert(0, entry);
    if (entries.length > 80) {
      entries.removeLast();
    }
    notifyListeners();
  }

  String analyzeLatest() {
    final entry = latest;
    if (entry == null) {
      return 'No diagnostic events recorded.';
    }

    final rx = entry.rxHex.isEmpty ? 'no RX bytes' : entry.rxHex;
    switch (entry.errorCode) {
      case 'TIMEOUT':
        return '${entry.stage.code} timed out. TX ${entry.txHex}. The BMS did not answer, often because polling was still in flight or factory mode was not ready. RX: $rx.';
      case 'CHECKSUM':
        return '${entry.stage.code} failed checksum validation. RX $rx does not match the UART V4 checksum, so the frame was discarded.';
      case '0x80':
        if (entry.stage == DiagnosticStage.enterFactory ||
            entry.stage == DiagnosticStage.unlockPassword) {
          return 'The BMS rejected factory-mode unlock with status 0x80. RX $rx. This usually means factory mode is locked or the password was not accepted. TX ${entry.txHex}.';
        }
        return 'The BMS rejected ${entry.stage.code} with status 0x80. RX $rx. TX ${entry.txHex}. ${entry.message}';
      case '0x81':
        return 'The BMS returned 0x81 during ${entry.stage.code}. Factory mode or a password unlock is required. RX $rx.';
      case '0x83':
        return 'The BMS returned password error 0x83 during ${entry.stage.code}. RX $rx. Re-enter the 6-character password and retry factory mode.';
      case '0x84':
        return 'BMS rejected the command (0x84: modification unsuccessful) — likely locked by password/security or unsupported factory mode on this firmware. '
            'If every BLE unlock and factory-mode attempt still returns 0x84, connect a USB-to-UART adapter (OTG) directly to the BMS UART port and unplug the Bluetooth dongle.';
      case 'OK':
        return '${entry.stage.code} succeeded. ${entry.message} TX ${entry.txHex}. RX $rx.';
      default:
        return '${entry.stage.code} failed with ${entry.errorCode}. ${entry.message} TX ${entry.txHex}. RX $rx.';
    }
  }

  String buildFullReport() {
    if (entries.isEmpty) {
      return 'PH B Pack panic / write report\nNo diagnostic events recorded.';
    }
    final buffer = StringBuffer()
      ..writeln('PH B Pack panic / write report')
      ..writeln('Events: ${entries.length}')
      ..writeln('Latest analysis: ${analyzeLatest()}')
      ..writeln();
    for (var i = 0; i < entries.length; i++) {
      buffer
        ..writeln('--- Event ${i + 1} ---')
        ..writeln(entries[i].toReadableText())
        ..writeln();
    }
    return buffer.toString().trim();
  }

  void clear() {
    if (entries.isEmpty) return;
    entries.clear();
    notifyListeners();
  }
}
