/// Jiabaida (JBD) software-board UART V4 constants.
///
/// Physical UART is 9600 bps, 8 data bits, no parity, 1 stop bit.
/// Bluetooth modules bridge that UART over BLE GATT.
class JbdConstants {
  JbdConstants._();

  static const int uartBaudRate = 9600;
  static const int uartDataBits = 8;
  static const int uartStopBits = 1;

  static const int startByte = 0xDD;
  static const int stopByte = 0x77;

  static const int modeRead = 0xA5;
  static const int modeWrite = 0x5A;

  static const int statusOk = 0x00;
  static const int statusError = 0x80;
  static const int statusInvalid = 0x81;
  static const int statusChecksum = 0x82;
  static const int statusPassword = 0x83;
  static const int statusModifyFailed = 0x84;

  static const int cmdBasicInfo = 0x03;
  static const int cmdCellVoltages = 0x04;
  static const int cmdHardwareVersion = 0x05;
  static const int cmdEnterFactory = 0x00;
  static const int cmdExitFactory = 0x01;
  static const int cmdUsePassword = 0x06;

  /// Verified JBD V4 password-clear register. Payload is length-prefixed
  /// ASCII `J1B2D4`. Confirm against the connected BMS firmware if a board
  /// rejects this write.
  static const int cmdClearPassword = 0x09;
  static const int cmdControl = 0x0A;
  static const int cmdParameters = 0xFA;
  static const int cmdMos = 0xE1;
  static const int cmdReset = 0xE3;

  /// Remaining capacity in 10 mAh units. Factory mode is required to write it.
  /// Documented in the JBD register map used by Overkill Solar / jbdtool.
  static const int cmdRemainingCapacity = 0xE0;

  /// First EEPROM configuration register. Parameter index N maps to 0x10 + N
  /// for the primary protection and capacity block.
  static const int eepromBase = 0x10;

  /// JBD UART V4 / companion register maps do not expose a native
  /// "restore factory defaults" opcode. MCU reset (0xE3 / 0x0A 0300) reboots
  /// the board and leaves EEPROM settings unchanged.
  static const bool supportsNativeFactoryReset = false;

  static const int factoryEnterKeyHi = 0x56;
  static const int factoryEnterKeyLo = 0x78;
  static const int factoryExitSaveHi = 0x28;
  static const int factoryExitSaveLo = 0x28;
  static const int factoryExitKeepHi = 0x00;
  static const int factoryExitKeepLo = 0x00;

  static const int controlResetMcuHi = 0x03;
  static const int controlResetMcuLo = 0x00;
  static const int controlClearProtectionHi = 0x04;
  static const int controlClearProtectionLo = 0x00;
  static const int controlClearHistoryHi = 0x02;
  static const int controlClearHistoryLo = 0x00;

  static const String bleServiceUuid = '0000ff00-0000-1000-8000-00805f9b34fb';
  static const String bleNotifyUuid = '0000ff01-0000-1000-8000-00805f9b34fb';
  static const String bleWriteUuid = '0000ff02-0000-1000-8000-00805f9b34fb';

  static const Duration responseTimeout = Duration(seconds: 3);
  static const Duration usbConnectTimeout = Duration(seconds: 8);
  static const Duration usbPermissionTimeout = Duration(seconds: 45);

  static const String usbNoRxHint =
      'USB TX was sent but 0 RX bytes came back. Check the GND connection, swap the RX/TX pins, and verify the Bluetooth dongle is unplugged.';
  static const Duration pollInterval = Duration(seconds: 2);
  static const Duration writeGap = Duration(milliseconds: 120);
  static const Duration writeSettle = Duration(milliseconds: 400);
  static const Duration factoryPrepareDelay = Duration(milliseconds: 300);
}
