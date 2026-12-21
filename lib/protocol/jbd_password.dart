import 'jbd_constants.dart';
import 'jbd_frame.dart';

/// JBD firmware 0x16+ password registers used before factory mode.
class JbdPassword {
  JbdPassword._();

  static const String defaultPassword = '000000';
  static const String clearPasswordKey = 'J1B2D4';

  static JbdRequest usePasswordRequest(String password) {
    final digits = _sixChars(password);
    return JbdRequest.write(JbdConstants.cmdUsePassword, [
      digits.length,
      ...digits.codeUnits,
    ]);
  }

  static JbdRequest clearPasswordRequest() {
    return JbdRequest.write(JbdConstants.cmdClearPassword, [
      clearPasswordKey.length,
      ...clearPasswordKey.codeUnits,
    ]);
  }

  static String _sixChars(String password) {
    final trimmed = password.trim();
    if (trimmed.length >= 6) return trimmed.substring(0, 6);
    return trimmed.padRight(6, '0');
  }
}
