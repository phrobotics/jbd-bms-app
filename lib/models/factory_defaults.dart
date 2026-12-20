import '../protocol/jbd_frame.dart';
import 'battery_chemistry.dart';
import 'bms_parameters.dart';

/// Company-style JBD protection defaults, scaled by chemistry and cell count.
///
/// Pack identity values that belong to the installed battery (capacity, cell
/// count, shunt, NTC map, current limits) are copied from [current] so a
/// factory reset restores protection settings without rewriting the pack size.
class FactoryDefaultProfile {
  const FactoryDefaultProfile({
    required this.chemistry,
    required this.cellCount,
    required this.parameters,
    required this.registers,
  });

  final BatteryChemistry chemistry;
  final int cellCount;
  final BmsParameters parameters;
  final Map<int, int> registers;

  factory FactoryDefaultProfile.forPack({
    required BatteryChemistry chemistry,
    required int cellCount,
    required BmsParameters current,
  }) {
    final cells = cellCount < 1 ? 1 : cellCount;
    final nmc = chemistry == BatteryChemistry.nmc;

    final cellOv = nmc ? 4200 : 3650;
    final cellOvRel = nmc ? 4100 : 3500;
    final cellUv = nmc ? 2800 : 2500;
    final cellUvRel = nmc ? 3000 : 2800;
    final cellFull = nmc ? 4200 : 3600;
    final cellEmpty = nmc ? 3000 : 2700;
    final balanceStart = nmc ? 4000 : 3400;
    const balanceWindow = 20;
    final hwOv = nmc ? 4250 : 3900;
    final hwUv = nmc ? 2500 : 2000;

    final packOv = ((cellOv * cells) / 10).round();
    final packOvRel = ((cellOvRel * cells) / 10).round();
    final packUv = ((cellUv * cells) / 10).round();
    final packUvRel = ((cellUvRel * cells) / 10).round();

    final registers = <int, int>{
      0x12: cellFull,
      0x13: cellEmpty,
      0x18: celsiusToJbdTemp(55),
      0x19: celsiusToJbdTemp(50),
      0x1A: celsiusToJbdTemp(0),
      0x1B: celsiusToJbdTemp(5),
      0x1C: celsiusToJbdTemp(70),
      0x1D: celsiusToJbdTemp(60),
      0x1E: celsiusToJbdTemp(-20),
      0x1F: celsiusToJbdTemp(-10),
      0x20: packOv,
      0x21: packOvRel,
      0x22: packUv,
      0x23: packUvRel,
      0x24: cellOv,
      0x25: cellOvRel,
      0x26: cellUv,
      0x27: cellUvRel,
      0x2A: balanceStart,
      0x2B: balanceWindow,
      0x2D: current.functionConfig | 0x000C,
      0x2F: cells,
      0x32: nmc ? 4000 : 3330,
      0x33: nmc ? 3850 : 3300,
      0x34: nmc ? 3700 : 3270,
      0x35: nmc ? 3500 : 3220,
      0x36: hwOv,
      0x37: hwUv,
      0x3A: 0x0202,
      0x3B: 0x0202,
      0x3C: 0x0202,
      0x3D: 0x0202,
      0x3E: 0x0A0A,
      0x3F: 0x0A0A,
    };

    final merged = BmsParameters(
      designCapacityAh: current.designCapacityAh,
      cycleCapacityAh: current.cycleCapacityAh,
      cellFullMv: cellFull,
      cellEmptyMv: cellEmpty,
      cellCount: cells,
      chargeOverTempC: 55,
      chargeOverTempReleaseC: 50,
      chargeUnderTempC: 0,
      chargeUnderTempReleaseC: 5,
      dischargeOverTempC: 70,
      dischargeOverTempReleaseC: 60,
      dischargeUnderTempC: -20,
      dischargeUnderTempReleaseC: -10,
      packOverVoltageV: packOv / 100.0,
      packOverVoltageReleaseV: packOvRel / 100.0,
      packUnderVoltageV: packUv / 100.0,
      packUnderVoltageReleaseV: packUvRel / 100.0,
      cellOverVoltageMv: cellOv,
      cellOverVoltageReleaseMv: cellOvRel,
      cellUnderVoltageMv: cellUv,
      cellUnderVoltageReleaseMv: cellUvRel,
      chargeOverCurrentA: current.chargeOverCurrentA,
      dischargeOverCurrentA: current.dischargeOverCurrentA,
      balanceStartMv: balanceStart,
      balanceWindowMv: balanceWindow,
      shuntRaw: current.shuntRaw,
      functionConfig: current.functionConfig | 0x000C,
      ntcConfig: current.ntcConfig,
      hardwareCellOverVoltageMv: hwOv,
      hardwareCellUnderVoltageMv: hwUv,
    );

    return FactoryDefaultProfile(
      chemistry: chemistry,
      cellCount: cells,
      parameters: merged,
      registers: registers,
    );
  }
}
