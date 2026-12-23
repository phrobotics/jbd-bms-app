import '../protocol/jbd_frame.dart';
import '../protocol/uart_debug_entry.dart';

/// Shared UART read/write surface used by BLE and USB-OTG transports.
abstract class JbdTransport {
  bool get isConnected;
  Stream<String> get logs;
  Stream<UartDebugEntry> get packets;
  String get lastTxHex;
  String get lastRxHex;
  int? get lastRxStatus;

  Future<JbdResponse> send(
    JbdRequest request, {
    Duration? timeout,
    bool retryOnTimeout = true,
  });

  Future<void> waitUntilIdle();
  void flushRx();
  void logStep(String message);
  Future<void> disconnect();
  Future<void> dispose();
}
