import '../protocol/jbd_frame.dart';
import 'battery_chemistry.dart';

/// Live EEPROM / 0xFA parameter snapshot used by the Parameters tab.
class BmsParameters {
  const BmsParameters({
    required this.designCapacityAh,
    required this.cycleCapacityAh,
    required this.cellFullMv,
    required this.cellEmptyMv,
    required this.cellCount,
    required this.chargeOverTempC,
    required this.chargeOverTempReleaseC,
    required this.chargeUnderTempC,
    required this.chargeUnderTempReleaseC,
    required this.dischargeOverTempC,
    required this.dischargeOverTempReleaseC,
    required this.dischargeUnderTempC,
    required this.dischargeUnderTempReleaseC,
    required this.packOverVoltageV,
    required this.packOverVoltageReleaseV,
    required this.packUnderVoltageV,
    required this.packUnderVoltageReleaseV,
    required this.cellOverVoltageMv,
    required this.cellOverVoltageReleaseMv,
    required this.cellUnderVoltageMv,
    required this.cellUnderVoltageReleaseMv,
    required this.chargeOverCurrentA,
    required this.dischargeOverCurrentA,
    required this.balanceStartMv,
    required this.balanceWindowMv,
    required this.shuntRaw,
    required this.functionConfig,
    required this.ntcConfig,
    required this.hardwareCellOverVoltageMv,
    required this.hardwareCellUnderVoltageMv,
  });

  final double designCapacityAh;
  final double cycleCapacityAh;
  final int cellFullMv;
  final int cellEmptyMv;
  final int cellCount;
  final double chargeOverTempC;
  final double chargeOverTempReleaseC;
  final double chargeUnderTempC;
  final double chargeUnderTempReleaseC;
  final double dischargeOverTempC;
  final double dischargeOverTempReleaseC;
  final double dischargeUnderTempC;
  final double dischargeUnderTempReleaseC;
  final double packOverVoltageV;
  final double packOverVoltageReleaseV;
  final double packUnderVoltageV;
  final double packUnderVoltageReleaseV;
  final int cellOverVoltageMv;
  final int cellOverVoltageReleaseMv;
  final int cellUnderVoltageMv;
  final int cellUnderVoltageReleaseMv;
  final double chargeOverCurrentA;
  final double dischargeOverCurrentA;
  final int balanceStartMv;
  final int balanceWindowMv;
  final int shuntRaw;
  final int functionConfig;
  final int ntcConfig;
  final int hardwareCellOverVoltageMv;
  final int hardwareCellUnderVoltageMv;

  BatteryChemistry get inferredChemistry {
    if (cellOverVoltageMv >= 4000 || cellFullMv >= 4000) {
      return BatteryChemistry.nmc;
    }
    return BatteryChemistry.lfp;
  }

  BmsParameters copyWith({
    double? designCapacityAh,
    int? cellCount,
    int? cellOverVoltageMv,
    int? cellOverVoltageReleaseMv,
    int? cellUnderVoltageMv,
    int? cellUnderVoltageReleaseMv,
    double? packOverVoltageV,
    double? packOverVoltageReleaseV,
    double? packUnderVoltageV,
    double? packUnderVoltageReleaseV,
    double? chargeOverTempC,
    double? dischargeOverTempC,
    int? balanceStartMv,
    int? balanceWindowMv,
    double? chargeOverCurrentA,
    double? dischargeOverCurrentA,
  }) {
    return BmsParameters(
      designCapacityAh: designCapacityAh ?? this.designCapacityAh,
      cycleCapacityAh: cycleCapacityAh,
      cellFullMv: cellFullMv,
      cellEmptyMv: cellEmptyMv,
      cellCount: cellCount ?? this.cellCount,
      chargeOverTempC: chargeOverTempC ?? this.chargeOverTempC,
      chargeOverTempReleaseC: chargeOverTempReleaseC,
      chargeUnderTempC: chargeUnderTempC,
      chargeUnderTempReleaseC: chargeUnderTempReleaseC,
      dischargeOverTempC: dischargeOverTempC ?? this.dischargeOverTempC,
      dischargeOverTempReleaseC: dischargeOverTempReleaseC,
      dischargeUnderTempC: dischargeUnderTempC,
      dischargeUnderTempReleaseC: dischargeUnderTempReleaseC,
      packOverVoltageV: packOverVoltageV ?? this.packOverVoltageV,
      packOverVoltageReleaseV:
          packOverVoltageReleaseV ?? this.packOverVoltageReleaseV,
      packUnderVoltageV: packUnderVoltageV ?? this.packUnderVoltageV,
      packUnderVoltageReleaseV:
          packUnderVoltageReleaseV ?? this.packUnderVoltageReleaseV,
      cellOverVoltageMv: cellOverVoltageMv ?? this.cellOverVoltageMv,
      cellOverVoltageReleaseMv:
          cellOverVoltageReleaseMv ?? this.cellOverVoltageReleaseMv,
      cellUnderVoltageMv: cellUnderVoltageMv ?? this.cellUnderVoltageMv,
      cellUnderVoltageReleaseMv:
          cellUnderVoltageReleaseMv ?? this.cellUnderVoltageReleaseMv,
      chargeOverCurrentA: chargeOverCurrentA ?? this.chargeOverCurrentA,
      dischargeOverCurrentA:
          dischargeOverCurrentA ?? this.dischargeOverCurrentA,
      balanceStartMv: balanceStartMv ?? this.balanceStartMv,
      balanceWindowMv: balanceWindowMv ?? this.balanceWindowMv,
      shuntRaw: shuntRaw,
      functionConfig: functionConfig,
      ntcConfig: ntcConfig,
      hardwareCellOverVoltageMv: hardwareCellOverVoltageMv,
      hardwareCellUnderVoltageMv: hardwareCellUnderVoltageMv,
    );
  }

  /// True when the protection values that factory reset rewrites match [other].
  bool matchesFactoryProfile(BmsParameters other) {
    return cellOverVoltageMv == other.cellOverVoltageMv &&
        cellOverVoltageReleaseMv == other.cellOverVoltageReleaseMv &&
        cellUnderVoltageMv == other.cellUnderVoltageMv &&
        cellUnderVoltageReleaseMv == other.cellUnderVoltageReleaseMv &&
        packOverVoltageV == other.packOverVoltageV &&
        packUnderVoltageV == other.packUnderVoltageV &&
        balanceStartMv == other.balanceStartMv &&
        balanceWindowMv == other.balanceWindowMv &&
        chargeOverTempC == other.chargeOverTempC &&
        dischargeOverTempC == other.dischargeOverTempC;
  }

  factory BmsParameters.fromRegisterMap(Map<int, int> registers) {
    int require(int address) {
      final value = registers[address];
      if (value == null) {
        throw StateError(
          'Missing parameter register 0x${address.toRadixString(16)}',
        );
      }
      return value;
    }

    int optional(int address, int fallback) => registers[address] ?? fallback;

    final cellCount = require(0x2F);
    return BmsParameters(
      designCapacityAh: require(0x10) / 100.0,
      cycleCapacityAh: require(0x11) / 100.0,
      cellFullMv: require(0x12),
      cellEmptyMv: require(0x13),
      cellCount: cellCount,
      chargeOverTempC: jbdTempToCelsius(require(0x18)),
      chargeOverTempReleaseC: jbdTempToCelsius(require(0x19)),
      chargeUnderTempC: jbdTempToCelsius(require(0x1A)),
      chargeUnderTempReleaseC: jbdTempToCelsius(require(0x1B)),
      dischargeOverTempC: jbdTempToCelsius(require(0x1C)),
      dischargeOverTempReleaseC: jbdTempToCelsius(require(0x1D)),
      dischargeUnderTempC: jbdTempToCelsius(require(0x1E)),
      dischargeUnderTempReleaseC: jbdTempToCelsius(require(0x1F)),
      packOverVoltageV: require(0x20) / 100.0,
      packOverVoltageReleaseV: require(0x21) / 100.0,
      packUnderVoltageV: require(0x22) / 100.0,
      packUnderVoltageReleaseV: require(0x23) / 100.0,
      cellOverVoltageMv: require(0x24),
      cellOverVoltageReleaseMv: require(0x25),
      cellUnderVoltageMv: require(0x26),
      cellUnderVoltageReleaseMv: require(0x27),
      chargeOverCurrentA: _signed(require(0x28)) / 100.0,
      dischargeOverCurrentA: _signed(require(0x29)) / 100.0,
      balanceStartMv: require(0x2A),
      balanceWindowMv: require(0x2B),
      shuntRaw: require(0x2C),
      functionConfig: require(0x2D),
      ntcConfig: require(0x2E),
      hardwareCellOverVoltageMv: optional(0x36, require(0x24)),
      hardwareCellUnderVoltageMv: optional(0x37, require(0x26)),
    );
  }

  Map<int, int> toRegisterMap() {
    int unsignedCurrent(double amps) {
      final raw = (amps * 100).round();
      return raw < 0 ? raw + 0x10000 : raw;
    }

    return {
      0x10: (designCapacityAh * 100).round(),
      0x18: celsiusToJbdTemp(chargeOverTempC),
      0x1C: celsiusToJbdTemp(dischargeOverTempC),
      0x20: (packOverVoltageV * 100).round(),
      0x21: (packOverVoltageReleaseV * 100).round(),
      0x22: (packUnderVoltageV * 100).round(),
      0x23: (packUnderVoltageReleaseV * 100).round(),
      0x24: cellOverVoltageMv,
      0x25: cellOverVoltageReleaseMv,
      0x26: cellUnderVoltageMv,
      0x27: cellUnderVoltageReleaseMv,
      0x28: unsignedCurrent(chargeOverCurrentA),
      0x29: unsignedCurrent(dischargeOverCurrentA),
      0x2A: balanceStartMv,
      0x2B: balanceWindowMv,
      0x2F: cellCount,
    };
  }

  static int _signed(int value) => value >= 0x8000 ? value - 0x10000 : value;
}
