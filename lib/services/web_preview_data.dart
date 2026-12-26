import '../models/basic_info.dart';
import '../models/bms_parameters.dart';
import '../models/cell_voltages.dart';
import '../models/protection_status.dart';
import '../protocol/uart_debug_entry.dart';
import 'usb_serial_service.dart';

/// Sample pack used only by the Chrome / web UI preview.
class WebPreviewData {
  WebPreviewData._();

  static const bleName = 'PH-B-PACK-BLE';
  static const bleId = 'AA:BB:CC:DD:EE:FF';
  static const usbName = 'CH340 USB-UART';

  static BasicInfo basicInfo({
    int socPercent = 80,
    bool chargeMosOn = true,
    bool dischargeMosOn = true,
  }) {
    return BasicInfo(
      packVoltageV: 53.20,
      currentA: 8.40,
      residualCapacityAh: socPercent.toDouble(),
      nominalCapacityAh: 100,
      cycles: 12,
      manufactureDate: DateTime(2024, 6, 18),
      balanceBits: 0,
      protection: const ProtectionStatus(0),
      softwareVersion: '1.6',
      socPercent: socPercent,
      chargeMosOn: chargeMosOn,
      dischargeMosOn: dischargeMosOn,
      cellCount: 16,
      temperaturesC: const [25.4, 24.8, 25.1],
    );
  }

  static CellVoltages cells() {
    return CellVoltages([
      3580,
      3512,
      3324,
      3316,
      3320,
      3319,
      3322,
      3317,
      3325,
      3315,
      3288,
      3194,
      3040,
      2910,
      2765,
      2620,
    ]);
  }

  static BmsParameters parameters() {
    return BmsParameters.fromRegisterMap(const {
      0x10: 10000,
      0x11: 10000,
      0x12: 3600,
      0x13: 2700,
      0x18: 3281,
      0x19: 3231,
      0x1A: 2731,
      0x1B: 2781,
      0x1C: 3431,
      0x1D: 3331,
      0x1E: 2531,
      0x1F: 2631,
      0x20: 5840,
      0x21: 5600,
      0x22: 4000,
      0x23: 4480,
      0x24: 3650,
      0x25: 3500,
      0x26: 2500,
      0x27: 2800,
      0x28: 3000,
      0x29: 0x10000 - 3000,
      0x2A: 3400,
      0x2B: 20,
      0x2C: 10,
      0x2D: 0x000C,
      0x2E: 0x0003,
      0x2F: 16,
    });
  }

  static JbdUsbDeviceInfo usbDevice() {
    return const JbdUsbDeviceInfo(
      deviceId: 1,
      name: usbName,
      vid: 0x1A86,
      pid: 0x7523,
    );
  }

  static List<UartDebugEntry> uartLog() {
    return [
      UartDebugEntry(label: 'TX', hex: 'DD A5 03 00 FF FD 77'),
      UartDebugEntry(
        label: 'RX',
        hex:
            'DD 03 00 1B 14 C8 03 48 1F 40 27 10 00 0C 30 72 00 00 00 00 00 00 10 50 03 0F 02 0B 76 0B 82 FB FF 77',
      ),
      UartDebugEntry(label: 'TX', hex: 'DD A5 04 00 FF FC 77'),
      UartDebugEntry(
        label: 'RX',
        hex: 'DD 04 00 20 0C F9 0C F6 0C FC 0C F4 77',
      ),
      UartDebugEntry(
        label: 'RX',
        hex: 'DD 03 80 00 FF 80 77',
        errorStatus: true,
      ),
    ];
  }
}
