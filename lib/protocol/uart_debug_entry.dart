/// One TX/RX UART packet, or a factory-mode step marker, for the Parameters log.
class UartDebugEntry {
  UartDebugEntry({
    required this.label,
    required this.hex,
    this.errorStatus = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  final String label;
  final String hex;
  final bool errorStatus;
  final DateTime timestamp;

  bool get isPacket => label == 'TX' || label == 'RX';

  String? get statusByte {
    if (label != 'RX') return null;
    final parts = hex.split(' ').where((part) => part.isNotEmpty).toList();
    if (parts.length < 3) return null;
    return parts[2].toUpperCase();
  }

  bool get isAck => statusByte == '00';
  bool get isErrorAck =>
      errorStatus || (statusByte != null && statusByte != '00');

  String get line {
    final stamp = _stamp(timestamp);
    if (label == 'STEP') return '$stamp $hex';
    if (hex.isEmpty) return '$stamp $label';
    if (errorStatus) {
      final parts = hex.split(' ').where((part) => part.isNotEmpty).toList();
      final status = parts.length > 2 ? parts[2] : '80';
      return '$stamp $label $hex  ERROR 0x$status';
    }
    return '$stamp $label $hex';
  }

  static String _stamp(DateTime time) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    final ms = time.millisecond.toString().padLeft(3, '0');
    return '$hh:$mm:$ss.$ms';
  }
}
