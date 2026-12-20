/// UART V4 checksum: invert the 16-bit sum of the covered bytes, then add 1.
/// Equivalent to `0x10000 - sum(bytes)`.
int jbdChecksum(Iterable<int> bytes) {
  var sum = 0;
  for (final value in bytes) {
    sum = (sum + (value & 0xFF)) & 0xFFFF;
  }
  return (0x10000 - sum) & 0xFFFF;
}

int jbdRequestChecksum({
  required int command,
  required int length,
  required List<int> data,
}) {
  return jbdChecksum([command, length, ...data]);
}

int jbdResponseChecksum({
  required int status,
  required int length,
  required List<int> data,
}) {
  return jbdChecksum([status, length, ...data]);
}

String toHex(Iterable<int> bytes) {
  return bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');
}
