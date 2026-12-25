import 'jbd_constants.dart';
import 'jbd_frame.dart';

/// JBD firmware 0x16+ password registers used before factory mode.
class JbdPassword {
  JbdPassword._();

  static const String defaultPassword = '000000';

  /// Verified JBD V4 password-clear key written to register 0x09.
  /// Frame: `DD 5A 09 07 06 4A 31 42 32 44 34 FE 83 77`.
  static const String clearPasswordKey = 'J1B2D4';
  static const String blankPassword = '';

  static const String usbClearRequired =
      'Switch to USB (OTG) on the home screen to clear BMS password.';
  static const String usbClearUnsupported =
      'This BMS firmware may not support UART password clearing.';

  /// Common factory passwords tried automatically before prompting the user.
  static const List<String> autoTryPasswords = [
    '000000',
    '123456',
    '1234',
    '111111',
    blankPassword,
  ];

  static const String usbUartFallbackPrompt =
      'Bluetooth still returned 0x84 after every unlock and factory-mode attempt. '
      'Connect a USB-to-UART adapter (OTG) directly to the BMS UART port, '
      'unplug the Bluetooth dongle, then retry.';

  /// Length-prefixed 0x06 write: `DD 5A 06 07 06` + 6 raw numeric bytes.
  /// Password `000000` encodes as `00 00 00 00 00 00`, not ASCII `30 30 ...`.
  static JbdRequest usePasswordLengthPrefixedRequest(String password) {
    final digits = sixRaw(password);
    return JbdRequest.write(JbdConstants.cmdUsePassword, [
      digits.length,
      ...digits,
    ]);
  }

  /// Standard 0x06 write: `DD 5A 06 06` + 6 ASCII password bytes.
  static JbdRequest usePasswordStandardRequest(String password) {
    return JbdRequest.write(
      JbdConstants.cmdUsePassword,
      sixAscii(password).codeUnits,
    );
  }

  /// Unlock frames in the order they should be sent:
  /// raw-byte `DD 5A 06 07 06`, then ASCII fallback `DD 5A 06 06`.
  static List<JbdRequest> unlockRequests(String password) {
    return [
      usePasswordLengthPrefixedRequest(password),
      usePasswordStandardRequest(password),
    ];
  }

  /// Primary unlock frame. Prefer [unlockRequests] so the ASCII fallback runs.
  static JbdRequest usePasswordRequest(String password) {
    return usePasswordLengthPrefixedRequest(password);
  }

  static JbdRequest clearPasswordRequest() {
    return JbdRequest.write(JbdConstants.cmdClearPassword, [
      clearPasswordKey.length,
      ...clearPasswordKey.codeUnits,
    ]);
  }

  /// Encode a password as exactly 6 ASCII characters.
  ///
  /// Blank / clear password is sent as 6 spaces so it stays distinct from
  /// `000000`. Shorter values such as `1234` are padded on the right with `0`.
  static String sixAscii(String password) {
    final trimmed = password.trim();
    if (trimmed.isEmpty) return '      ';
    if (trimmed.length >= 6) return trimmed.substring(0, 6);
    return trimmed.padRight(6, '0');
  }

  /// Encode a password as 6 raw bytes. Digit `'0'` becomes `0x00`.
  static List<int> sixRaw(String password) {
    return sixAscii(password).codeUnits.map((unit) {
      if (unit >= 0x30 && unit <= 0x39) return unit - 0x30;
      return unit;
    }).toList();
  }

  static String labelFor(String password) {
    return password.trim().isEmpty ? 'blank/clear' : password.trim();
  }
}
