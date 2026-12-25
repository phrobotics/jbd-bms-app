import 'jbd_constants.dart';
import 'jbd_frame.dart';
import 'jbd_parameters.dart';

/// Remaining-capacity / SOC helpers for JBD UART V4.
///
/// Register `0xE0` stores remaining capacity as a big-endian U16 in 10 mAh
/// units. Writes use the same `DD 5A <reg> <len> <data> <checksum> 77`
/// framing as the other factory-mode EEPROM writes.
class JbdSocCodec {
  JbdSocCodec._();

  static const String unsupportedWriteMessage =
      'This BMS rejected the remaining-capacity write. Set the correct '
      'Nominal Capacity, Cycle Capacity, and Single Full Voltage, then charge '
      'the pack to full so the BMS auto-resets SOC to 100%.';

  /// Convert pack capacity in Ah to the 10 mAh raw unit used by 0x03 / 0xE0.
  static int ahToRaw(double ampHours) {
    return (ampHours * 100).round().clamp(0, 0xFFFF);
  }

  static int rawToMah(int remainingRaw) => remainingRaw * 10;

  static double rawToAh(int remainingRaw) => remainingRaw / 100.0;

  /// Remaining capacity raw value for a target SOC against nominal capacity.
  static int remainingRawFromSoc({
    required int socPercent,
    required double nominalAh,
  }) {
    final soc = socPercent.clamp(0, 100);
    final nominalRaw = ahToRaw(nominalAh);
    if (nominalRaw <= 0) return 0;
    return ((nominalRaw * soc) / 100).round().clamp(0, nominalRaw);
  }

  static JbdRequest writeRemainingCapacity(int remainingRaw) {
    return JbdParameterCodec.writeRegister(
      JbdConstants.cmdRemainingCapacity,
      remainingRaw.clamp(0, 0xFFFF),
    );
  }
}
