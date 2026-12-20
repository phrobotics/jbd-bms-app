/// One TX/RX UART packet, or a factory-mode step marker, for the Parameters log.
class UartDebugEntry {
  const UartDebugEntry({
    required this.label,
    required this.hex,
    this.errorStatus = false,
  });

  final String label;
  final String hex;
  final bool errorStatus;

  bool get isPacket => label == 'TX' || label == 'RX';

  String get line {
    if (label == 'STEP') return hex;
    if (hex.isEmpty) return label;
    if (errorStatus) return '$label $hex  ERROR 0x80';
    return '$label $hex';
  }
}
