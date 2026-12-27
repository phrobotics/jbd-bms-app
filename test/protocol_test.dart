import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_bms/models/basic_info.dart';
import 'package:jbd_bms/models/battery_chemistry.dart';
import 'package:jbd_bms/models/bms_qr_code.dart';
import 'package:jbd_bms/models/bms_parameters.dart';
import 'package:jbd_bms/models/cell_voltages.dart';
import 'package:jbd_bms/models/factory_defaults.dart';
import 'package:jbd_bms/models/mos_control.dart';
import 'package:jbd_bms/models/parameter_reset.dart';
import 'package:jbd_bms/models/protection_status.dart';
import 'package:jbd_bms/protocol/jbd_checksum.dart';
import 'package:jbd_bms/protocol/jbd_constants.dart';
import 'package:jbd_bms/protocol/jbd_frame.dart';
import 'package:jbd_bms/models/diagnostic_report.dart';
import 'package:jbd_bms/models/widget_snapshot.dart';
import 'package:jbd_bms/protocol/jbd_parameters.dart';
import 'package:jbd_bms/protocol/jbd_password.dart';
import 'package:jbd_bms/protocol/jbd_soc.dart';
import 'package:jbd_bms/protocol/uart_debug_entry.dart';
import 'package:jbd_bms/models/connection_mode.dart';
import 'package:jbd_bms/services/discharge_ah_tracker.dart';
import 'package:jbd_bms/services/pro_access_config.dart';
import 'package:jbd_bms/services/last_bms_store.dart';
import 'package:jbd_bms/services/widget_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('UART baud rate is 9600', () {
    expect(JbdConstants.uartBaudRate, 9600);
  });

  test('factory mode prepare waits 300ms before enter/unlock writes', () {
    expect(JbdConstants.factoryPrepareDelay, const Duration(milliseconds: 300));
  });

  test('read basic info frame matches documented checksum', () {
    final frame = JbdRequest.read(JbdConstants.cmdBasicInfo).toBytes();
    expect(toHex(frame), 'DD A5 03 00 FF FD 77');
  });

  test('read cell voltage frame matches documented checksum', () {
    final frame = JbdRequest.read(JbdConstants.cmdCellVoltages).toBytes();
    expect(toHex(frame), 'DD A5 04 00 FF FC 77');
  });

  test('MOS close-discharge frame matches documented example', () {
    final frame = MosControl.request(MosControlAction.closeDischarge).toBytes();
    expect(toHex(frame), 'DD 5A E1 02 00 02 FF 1B 77');
  });

  test('factory enter and exit-save frames use 0xDD/0x77', () {
    expect(
      toHex(ParameterReset.enterFactoryRequest().toBytes()),
      'DD 5A 00 02 56 78 FF 30 77',
    );
    expect(
      toHex(ParameterReset.exitFactorySaveRequest().toBytes()),
      'DD 5A 01 02 28 28 FF AD 77',
    );
  });

  test('EEPROM register writes use factory-mode UART frames', () {
    final frame = JbdParameterCodec.writeRegister(0x24, 4200).toBytes();
    expect(toHex(frame), 'DD 5A 24 02 10 68 FF 62 77');
  });

  test('SOC remaining-capacity write uses register 0xE0 in 10mAh units', () {
    expect(
      JbdSocCodec.remainingRawFromSoc(socPercent: 80, nominalAh: 100),
      8000,
    );
    expect(JbdSocCodec.rawToMah(8000), 80000);
    final frame = JbdSocCodec.writeRemainingCapacity(8000).toBytes();
    expect(frame[0], 0xDD);
    expect(frame[1], 0x5A);
    expect(frame[2], 0xE0);
    expect(frame[3], 0x02);
    expect(frame.sublist(4, 6), [0x1F, 0x40]);
    expect(frame.last, 0x77);
    expect(
      toHex(frame),
      toHex(JbdParameterCodec.writeRegister(0xE0, 8000).toBytes()),
    );
  });

  test('password unlock tries raw 0x06 bytes then ASCII fallback', () {
    expect(
      toHex(JbdPassword.usePasswordLengthPrefixedRequest('000000').toBytes()),
      'DD 5A 06 07 06 00 00 00 00 00 00 FF ED 77',
    );
    expect(
      toHex(JbdPassword.usePasswordStandardRequest('000000').toBytes()),
      'DD 5A 06 06 30 30 30 30 30 30 FE D4 77',
    );
    expect(
      JbdPassword.unlockRequests(
        '000000',
      ).map((request) => toHex(request.toBytes())),
      [
        'DD 5A 06 07 06 00 00 00 00 00 00 FF ED 77',
        'DD 5A 06 06 30 30 30 30 30 30 FE D4 77',
      ],
    );
    expect(JbdPassword.sixRaw('123456'), [1, 2, 3, 4, 5, 6]);
    expect(
      toHex(JbdPassword.clearPasswordRequest().toBytes()),
      'DD 5A 09 07 06 4A 31 42 32 44 34 FE 83 77',
    );
  });

  test('auto-try helper includes common defaults and blank password', () {
    expect(JbdPassword.autoTryPasswords, [
      '000000',
      '123456',
      '1234',
      '111111',
      '',
    ]);
    expect(JbdPassword.sixAscii('1234'), '123400');
    expect(JbdPassword.sixAscii(''), '      ');
    expect(
      JbdPassword.usbUartFallbackPrompt,
      contains('USB-to-UART adapter (OTG)'),
    );
  });

  test('diagnostic store ignores nothing it records and analyzes 0x80', () {
    final store = DiagnosticReportStore();
    store.add(
      DiagnosticEntry(
        timestamp: DateTime(2026, 12, 21, 8, 30),
        stage: DiagnosticStage.enterFactory,
        txHex: 'DD 5A 00 02 56 78 FF 30 77',
        rxHex: 'DD 00 80 00 FF 80 77',
        errorCode: '0x80',
        message: 'Could not enter factory mode',
        snapshot: const BatterySnapshot(
          cellMillivolts: [3300, 3298],
          temperaturesC: [25.0],
          protectionBits: 0,
          protectionLabels: [],
        ),
      ),
    );

    expect(store.analyzeLatest(), contains('0x80'));
    expect(store.buildFullReport(), contains('ENTER_FACTORY'));
    store.clear();
    expect(store.entries, isEmpty);
  });

  test('panic analysis explains factory-mode status 0x84', () {
    final store = DiagnosticReportStore();
    store.add(
      DiagnosticEntry(
        timestamp: DateTime(2026, 12, 21, 9, 36),
        stage: DiagnosticStage.enterFactory,
        txHex: 'DD 5A 00 02 56 78 FF 30 77',
        rxHex: 'DD 00 84 00 FF 7C 77',
        errorCode: '0x84',
        message: 'Could not enter factory mode',
        snapshot: const BatterySnapshot(
          cellMillivolts: [3300],
          temperaturesC: [25.0],
          protectionBits: 0,
          protectionLabels: [],
        ),
      ),
    );

    expect(
      store.analyzeLatest(),
      'BMS rejected the command (0x84: modification unsuccessful) — likely locked by password/security or unsupported factory mode on this firmware. '
      'If every BLE unlock and factory-mode attempt still returns 0x84, connect a USB-to-UART adapter (OTG) directly to the BMS UART port and unplug the Bluetooth dongle.',
    );
  });

  test(
    'widget snapshot and settings persist for the home-screen widget',
    () async {
      final bytes = _hex(
        'DD 03 00 1B 17 00 00 00 02 D0 03 E8 00 00 20 78 00 00 00 00 00 00 10 48 03 0F 02 0B 76 0B 82 FB FF 77',
      );
      final info = BasicInfo.fromResponse(JbdResponse.parse(bytes));
      final snapshot = WidgetSnapshot.fromBasicInfo(
        info,
        connected: true,
        deviceName: 'JBD-TEST',
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1),
      );

      expect(snapshot.socPercent, info.socPercent);
      expect(snapshot.charging, info.isCharging);
      expect(snapshot.toPrefs()['eta'], snapshot.etaLabel);
      expect(
        WidgetSnapshot.estimateEta(
          currentA: 8.4,
          residualAh: 76,
          nominalAh: 100,
          charging: true,
        ),
        '2h 51m',
      );
      expect(
        WidgetSnapshot.estimateEta(
          currentA: 0,
          residualAh: 76,
          nominalAh: 100,
          charging: false,
        ),
        '--',
      );
      expect(
        WidgetSnapshot.fromPrefs(snapshot.toPrefs()).voltageV,
        snapshot.voltageV,
      );

      const settings = WidgetSettings(
        theme: WidgetThemeStyle.translucent,
        opacity: 0.7,
        accentId: 'cyan',
        layout: WidgetLayoutStyle.compact,
        liveSync: true,
        interval: WidgetUpdateInterval.seconds30,
      );
      await settings.save();
      final prefs = await SharedPreferences.getInstance();
      final restored = WidgetSettings.fromPrefs(prefs);
      expect(restored.theme, WidgetThemeStyle.translucent);
      expect(restored.accentId, 'cyan');
      expect(restored.layout, WidgetLayoutStyle.compact);
      expect(restored.liveSync, isTrue);
      expect(restored.interval, WidgetUpdateInterval.seconds30);

      final reconnecting = WidgetSnapshot.reconnecting(
        info: info,
        deviceName: 'JBD-TEST',
        previous: snapshot,
      );
      expect(reconnecting.linkState, 'reconnecting');
      expect(reconnecting.statusLabel, 'Reconnecting');
      expect(reconnecting.socPercent, snapshot.socPercent);
    },
  );

  test('last connected BMS is remembered for BLE auto-reconnect', () async {
    final store = LastBmsStore();
    await store.save(
      deviceId: 'AA:BB:CC:DD:EE:FF',
      name: 'JBD-TEST',
      mode: BmsLinkMode.ble,
    );
    final loaded = await store.load();
    expect(loaded, isNotNull);
    expect(loaded!.deviceId, 'AA:BB:CC:DD:EE:FF');
    expect(loaded.name, 'JBD-TEST');
    expect(loaded.isBle, isTrue);
    expect(loaded.autoReconnect, isTrue);

    await store.setAutoReconnect(false);
    expect((await store.load())!.autoReconnect, isFalse);

    await store.forget();
    expect(await store.load(), isNull);
  });

  test('parses documented basic info response', () {
    final bytes = _hex(
      'DD 03 00 1B 17 00 00 00 02 D0 03 E8 00 00 20 78 00 00 00 00 00 00 10 48 03 0F 02 0B 76 0B 82 FB FF 77',
    );
    final response = JbdResponse.parse(bytes);
    final info = BasicInfo.fromResponse(response);

    expect(info.packVoltageV, closeTo(58.88, 0.001));
    expect(info.currentA, 0);
    expect(info.residualCapacityAh, closeTo(7.2, 0.001));
    expect(info.nominalCapacityAh, closeTo(10.0, 0.001));
    expect(info.socPercent, 72);
    expect(info.chargeMosOn, isTrue);
    expect(info.dischargeMosOn, isTrue);
    expect(info.cellCount, 15);
    expect(info.temperaturesC, hasLength(2));
    expect(info.temperaturesC[0], closeTo(20.3, 0.05));
    expect(info.manufactureDate, DateTime(2016, 3, 24));
  });

  test('cell fill uses chemistry voltage windows and clamps cleanly', () {
    expect(BatteryChemistry.lfp.fillForVolts(2.50), 0);
    expect(BatteryChemistry.lfp.fillForVolts(3.65), 1);
    expect(BatteryChemistry.lfp.fillForVolts(3.075), closeTo(0.5, 0.001));
    expect(BatteryChemistry.lfp.fillForVolts(2.20), 0);
    expect(BatteryChemistry.lfp.fillForVolts(3.80), 1);
    expect(BatteryChemistry.nmc.fillForVolts(3.00), 0);
    expect(BatteryChemistry.nmc.fillForVolts(4.20), 1);
    expect(BatteryChemistry.nmc.fillForVolts(3.60), closeTo(0.5, 0.001));
    expect(BatteryChemistry.nmc.fillForMillivolts(4102), closeTo(0.918, 0.001));
  });

  test(
    'Ah tracker integrates discharge current and ignores charge current',
    () async {
      var now = DateTime(2026, 1, 1, 12);
      final tracker = DischargeAhTracker()
        ..clock = (() => now)
        ..enableTicker = false;
      final discharging = _ahInfo(currentA: -10, voltage: 53.2);
      tracker.start(discharging);
      now = now.add(const Duration(minutes: 6));
      tracker.onReading(discharging);
      expect(tracker.snapshot.dischargedAh, closeTo(1.0, 0.001));
      expect(tracker.snapshot.capacityLabel, '1.00 Ah');
      expect(tracker.snapshot.elapsedLabel, '00:06:00');

      now = now.add(const Duration(minutes: 6));
      tracker.onReading(_ahInfo(currentA: 8.4, voltage: 53.1));
      expect(tracker.snapshot.dischargedAh, closeTo(2.0, 0.001));
      now = now.add(const Duration(minutes: 6));
      tracker.onReading(_ahInfo(currentA: 8.4, voltage: 53.1));
      expect(tracker.snapshot.dischargedAh, closeTo(2.0, 0.001));

      await tracker.pause();
      now = now.add(const Duration(minutes: 6));
      tracker.onReading(discharging);
      expect(tracker.snapshot.dischargedAh, closeTo(2.0, 0.001));
      tracker.dispose();
    },
  );

  test(
    'Ah tracker shows hundredths of an Ah and persists the active reading',
    () async {
      var now = DateTime(2026, 1, 1, 12);
      final tracker = DischargeAhTracker()
        ..clock = (() => now)
        ..enableTicker = false;
      tracker.start(_ahInfo(currentA: -2, voltage: 52.8));
      now = now.add(const Duration(minutes: 9));
      tracker.onReading(_ahInfo(currentA: -2, voltage: 52.4));
      expect(tracker.snapshot.dischargedAh, closeTo(0.3, 0.001));
      expect(tracker.snapshot.capacityLabel, '0.30 Ah');
      await tracker.pause();

      final restored = DischargeAhTracker();
      await restored.load();
      expect(restored.snapshot.dischargedAh, closeTo(0.3, 0.001));
      expect(restored.snapshot.startVoltageV, closeTo(52.8, 0.001));
      tracker.dispose();
      restored.dispose();
    },
  );

  test('temporary Pro passwords accept only the test values', () {
    expect(ProAccessConfig.accepts('123456'), isTrue);
    expect(ProAccessConfig.accepts('0000'), isTrue);
    expect(ProAccessConfig.accepts('000000'), isFalse);
    expect(ProAccessConfig.accepts('wrong'), isFalse);
  });

  test('parses cell voltages and reassembles split BLE chunks', () {
    final bytes = _hex(
      'DD 04 00 1E 0F 66 0F 63 0F 63 0F 64 0F 3E 0F 63 0F 37 0F 5B 0F 65 0F 3B 0F 63 0F 63 0F 3C 0F 66 0F 3D F9 F9 77',
    );
    final assembler = JbdFrameAssembler();
    expect(assembler.add(bytes.sublist(0, 10)), isEmpty);
    final frames = assembler.add(bytes.sublist(10));
    expect(frames, hasLength(1));

    final cells = CellVoltages.fromResponse(frames.single);
    expect(cells.cellCount, 15);
    expect(cells.millivolts.first, 0x0F66);
    expect(cells.millivolts.last, 0x0F3D);
  });

  test('assembler skips a corrupt UART frame and keeps the next valid one', () {
    final valid = _hex(
      'DD 04 00 1E 0F 66 0F 63 0F 63 0F 64 0F 3E 0F 63 0F 37 0F 5B 0F 65 0F 3B 0F 63 0F 63 0F 3C 0F 66 0F 3D F9 F9 77',
    );
    final corrupt = [...valid]..[valid.length - 3] = 0x00;
    final assembler = JbdFrameAssembler();
    final frames = assembler.add([...corrupt, ...valid]);
    expect(frames, hasLength(1));
    expect(frames.single.command, 0x04);
  });

  test('USB UART debug lines keep timestamps and raw hex', () {
    final entry = UartDebugEntry(
      label: 'TX',
      hex: 'DD A5 03 00 FF FD 77',
      timestamp: DateTime(2026, 12, 24, 8, 45, 1, 23),
    );
    expect(entry.line, contains('08:45:01.023'));
    expect(entry.line, contains('TX DD A5 03 00 FF FD 77'));
    expect(JbdConstants.uartBaudRate, 9600);
    expect(JbdConstants.usbNoRxHint, contains('swap the RX/TX pins'));
    expect(JbdConstants.usbNoRxHint, contains('Bluetooth dongle is unplugged'));
  });

  test('JBD UART V4 has no native restore-defaults opcode', () {
    expect(JbdConstants.supportsNativeFactoryReset, isFalse);
  });

  test('LFP and NMC factory profiles scale pack limits by cell count', () {
    final current = BmsParameters.fromRegisterMap(_sampleRegisters());
    final lfp = FactoryDefaultProfile.forPack(
      chemistry: BatteryChemistry.lfp,
      cellCount: 16,
      current: current,
    );
    final nmc = FactoryDefaultProfile.forPack(
      chemistry: BatteryChemistry.nmc,
      cellCount: 16,
      current: current,
    );

    expect(lfp.parameters.cellOverVoltageMv, 3650);
    expect(lfp.parameters.cellUnderVoltageMv, 2500);
    expect(lfp.parameters.packOverVoltageV, closeTo(58.40, 0.001));
    expect(nmc.parameters.cellOverVoltageMv, 4200);
    expect(nmc.parameters.cellUnderVoltageMv, 2800);
    expect(nmc.parameters.packOverVoltageV, closeTo(67.20, 0.001));
    expect(lfp.parameters.designCapacityAh, current.designCapacityAh);
    expect(lfp.registers[0x24], 3650);
  });

  test('0xFA parameter read request encodes start index and count', () {
    final frame = JbdParameterCodec.readFa(20, 4).toBytes();
    expect(frame[0], 0xDD);
    expect(frame[1], 0xA5);
    expect(frame[2], 0xFA);
    expect(frame[3], 0x03);
    expect(frame.sublist(4, 7), [0x00, 0x14, 0x04]);
    expect(frame.last, 0x77);
  });

  test('QR parser extracts MAC, serial, and key-value BMS identifiers', () {
    expect(BmsQrCode.parse('A4:C1:38:12:34:56').mac, 'A4:C1:38:12:34:56');
    expect(BmsQrCode.parse('A4-C1-38-12-34-56').displayId, 'A4:C1:38:12:34:56');
    expect(BmsQrCode.parse('A4C138123456').mac, 'A4:C1:38:12:34:56');
    expect(
      BmsQrCode.parse('MAC:A4-C1-38-12-34-56 SN:SP16S001').serial,
      'SP16S001',
    );
    expect(
      BmsQrCode.parse('{"mac":"A4C138123456","name":"JBD-SP16"}').name,
      'JBD-SP16',
    );
    expect(BmsQrCode.parse('SP16S-7788').serial, 'SP16S-7788');
    expect(
      BmsQrCode.parse(
        'A4:C1:38:12:34:56',
      ).matches(id: 'A4:C1:38:12:34:56', deviceName: 'JBD-SP16'),
      isTrue,
    );
    expect(
      BmsQrCode.parse(
        'SP16S-7788',
      ).matches(id: '11:22:33:44:55:66', deviceName: 'JBD-SP16S-7788'),
      isTrue,
    );
  });
}

BasicInfo _ahInfo({required double currentA, required double voltage}) {
  return BasicInfo(
    packVoltageV: voltage,
    currentA: currentA,
    residualCapacityAh: 80,
    nominalCapacityAh: 100,
    cycles: 1,
    manufactureDate: null,
    balanceBits: 0,
    protection: const ProtectionStatus(0),
    softwareVersion: '1.0',
    socPercent: 80,
    chargeMosOn: true,
    dischargeMosOn: true,
    cellCount: 16,
    temperaturesC: const [25],
  );
}

Map<int, int> _sampleRegisters() {
  return {
    0x10: 10000,
    0x11: 10000,
    0x12: 4200,
    0x13: 3000,
    0x18: 3281,
    0x19: 3231,
    0x1A: 2731,
    0x1B: 2781,
    0x1C: 3431,
    0x1D: 3331,
    0x1E: 2531,
    0x1F: 2631,
    0x20: 6720,
    0x21: 6640,
    0x22: 4480,
    0x23: 4800,
    0x24: 4200,
    0x25: 4100,
    0x26: 2800,
    0x27: 3000,
    0x28: 3000,
    0x29: 0x10000 - 3000,
    0x2A: 4000,
    0x2B: 30,
    0x2C: 10,
    0x2D: 0x0004,
    0x2E: 0x0003,
    0x2F: 16,
    0x36: 4300,
    0x37: 2500,
  };
}

Uint8List _hex(String value) {
  final parts = value.split(RegExp(r'\s+'));
  return Uint8List.fromList(
    parts.map((part) => int.parse(part, radix: 16)).toList(),
  );
}
