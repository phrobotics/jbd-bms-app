enum BmsLinkMode { ble, usb }

extension BmsLinkModeLabel on BmsLinkMode {
  String get label {
    switch (this) {
      case BmsLinkMode.ble:
        return 'Bluetooth (BLE)';
      case BmsLinkMode.usb:
        return 'USB (OTG)';
    }
  }
}

enum BleCardLinkState { disconnected, connecting, connected }

enum BmsLinkStatus {
  disconnected,
  connectedBle,
  connectedUsb,
  permissionNeeded,
  reconnecting,
}

extension BmsLinkStatusLabel on BmsLinkStatus {
  String get label {
    switch (this) {
      case BmsLinkStatus.connectedUsb:
        return 'Connected via USB';
      case BmsLinkStatus.connectedBle:
        return 'Connected via BLE';
      case BmsLinkStatus.permissionNeeded:
        return 'Permission Needed';
      case BmsLinkStatus.reconnecting:
        return 'Out of range — Reconnecting...';
      case BmsLinkStatus.disconnected:
        return 'Disconnected';
    }
  }
}
