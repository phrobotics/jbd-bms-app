import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';

enum ParameterResetStep {
  enterFactory,
  resetMcu,
  resetMcuFallback,
  clearProtection,
  clearHistory,
  exitFactorySave,
}

/// Factory-mode and reset commands used to restore or reboot a JBD BMS.
///
/// UART V4 itself documents MOS control; parameter reset uses the companion
/// factory registers that JBD boards expose on the same 0xDD/0x77 framing:
/// - 0x00 / 0x5678 enter factory mode
/// - 0xE3 MCU / parameter reset
/// - 0x01 / 0x2828 exit factory mode, save EEPROM, clear error counters
class ParameterReset {
  const ParameterReset({
    required this.step,
    required this.success,
    required this.status,
    this.detail,
  });

  final ParameterResetStep step;
  final bool success;
  final int status;
  final String? detail;

  static JbdRequest enterFactoryRequest() {
    return JbdRequest.write(JbdConstants.cmdEnterFactory, const [
      JbdConstants.factoryEnterKeyHi,
      JbdConstants.factoryEnterKeyLo,
    ]);
  }

  static JbdRequest exitFactorySaveRequest() {
    return JbdRequest.write(JbdConstants.cmdExitFactory, const [
      JbdConstants.factoryExitSaveHi,
      JbdConstants.factoryExitSaveLo,
    ]);
  }

  static JbdRequest exitFactoryKeepRequest() {
    return JbdRequest.write(JbdConstants.cmdExitFactory, const [
      JbdConstants.factoryExitKeepHi,
      JbdConstants.factoryExitKeepLo,
    ]);
  }

  static JbdRequest resetMcuRequest() {
    return JbdRequest.write(JbdConstants.cmdReset, const [0x00, 0x00]);
  }

  static JbdRequest resetMcuFallbackRequest() {
    return JbdRequest.write(JbdConstants.cmdControl, const [
      JbdConstants.controlResetMcuHi,
      JbdConstants.controlResetMcuLo,
    ]);
  }

  static JbdRequest clearProtectionRequest() {
    return JbdRequest.write(JbdConstants.cmdControl, const [
      JbdConstants.controlClearProtectionHi,
      JbdConstants.controlClearProtectionLo,
    ]);
  }

  static JbdRequest clearHistoryRequest() {
    return JbdRequest.write(JbdConstants.cmdControl, const [
      JbdConstants.controlClearHistoryHi,
      JbdConstants.controlClearHistoryLo,
    ]);
  }

  factory ParameterReset.fromResponse(
    JbdResponse response,
    ParameterResetStep step,
  ) {
    final expected = switch (step) {
      ParameterResetStep.enterFactory => JbdConstants.cmdEnterFactory,
      ParameterResetStep.resetMcu => JbdConstants.cmdReset,
      ParameterResetStep.resetMcuFallback => JbdConstants.cmdControl,
      ParameterResetStep.clearProtection => JbdConstants.cmdControl,
      ParameterResetStep.clearHistory => JbdConstants.cmdControl,
      ParameterResetStep.exitFactorySave => JbdConstants.cmdExitFactory,
    };
    if (response.command != expected) {
      throw JbdProtocolException(
        'Expected 0x${expected.toRadixString(16)} for $step, '
        'got 0x${response.command.toRadixString(16)}',
      );
    }
    return ParameterReset(
      step: step,
      success: response.isOk,
      status: response.status,
      detail: response.isOk
          ? null
          : JbdStatusException(response.command, response.status).description,
    );
  }
}

class ParameterResetResult {
  const ParameterResetResult({required this.steps, required this.success});

  final List<ParameterReset> steps;
  final bool success;

  String get summary {
    if (success) {
      return 'Parameter reset completed';
    }
    final failed = steps.where((step) => !step.success).toList();
    if (failed.isEmpty) {
      return 'Parameter reset failed';
    }
    return failed
        .map((step) => '${step.step.name}: ${step.detail ?? 'failed'}')
        .join('; ');
  }
}
