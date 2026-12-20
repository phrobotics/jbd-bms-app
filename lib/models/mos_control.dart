import '../protocol/jbd_constants.dart';
import '../protocol/jbd_exception.dart';
import '../protocol/jbd_frame.dart';

/// UART V4 MOS control mask written to register 0xE1.
///
/// Bit 0 set = software-close charge MOS.
/// Bit 1 set = software-close discharge MOS.
enum MosControlAction {
  releaseAll(0x00, 'Release software MOS close'),
  closeCharge(0x01, 'Close charge MOS'),
  closeDischarge(0x02, 'Close discharge MOS'),
  closeBoth(0x03, 'Close charge and discharge MOS');

  const MosControlAction(this.mask, this.label);

  final int mask;
  final String label;

  bool get closesCharge => (mask & 0x01) != 0;
  bool get closesDischarge => (mask & 0x02) != 0;

  /// Build the mask that produces the requested FET conduction state.
  /// A closed software switch corresponds to a set disable bit.
  factory MosControlAction.fromDesiredState({
    required bool chargeOn,
    required bool dischargeOn,
  }) {
    final mask = (chargeOn ? 0 : 0x01) | (dischargeOn ? 0 : 0x02);
    return MosControlAction.values.firstWhere((action) => action.mask == mask);
  }
}

class MosControl {
  const MosControl({
    required this.action,
    required this.success,
    required this.status,
  });

  final MosControlAction action;
  final bool success;
  final int status;

  /// Host write payload is `00 XX` as documented by UART V4.
  static JbdRequest request(MosControlAction action) {
    return JbdRequest.write(JbdConstants.cmdMos, [0x00, action.mask]);
  }

  factory MosControl.fromResponse(
    JbdResponse response,
    MosControlAction action,
  ) {
    if (response.command != JbdConstants.cmdMos) {
      throw JbdProtocolException(
        'Expected 0xE1 MOS response, got 0x${response.command.toRadixString(16)}',
      );
    }
    return MosControl(
      action: action,
      success: response.isOk,
      status: response.status,
    );
  }
}
