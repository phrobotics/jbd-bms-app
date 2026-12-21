class JbdProtocolException implements Exception {
  JbdProtocolException(this.message, {this.bytes});

  final String message;
  final List<int>? bytes;

  @override
  String toString() => 'JbdProtocolException: $message';
}

class JbdTimeoutException implements Exception {
  JbdTimeoutException(this.message);

  final String message;

  @override
  String toString() => 'JbdTimeoutException: $message';
}

class JbdStatusException implements Exception {
  JbdStatusException(this.command, this.status);

  final int command;
  final int status;

  String get description {
    switch (status) {
      case 0x80:
        return 'Command does not exist';
      case 0x81:
        return 'Invalid operation (factory mode or password required)';
      case 0x82:
        return 'Checksum error';
      case 0x83:
        return 'Password pairing error';
      case 0x84:
        return 'Modification unsuccessful';
      default:
        return 'BMS returned status 0x${status.toRadixString(16).padLeft(2, '0')}';
    }
  }

  @override
  String toString() =>
      'JbdStatusException: command 0x${command.toRadixString(16)}: $description';
}

class FactoryModeLockedException implements Exception {
  FactoryModeLockedException(this.message, {this.rxHex = '', this.status});

  final String message;
  final String rxHex;
  final int? status;

  @override
  String toString() => message;
}
