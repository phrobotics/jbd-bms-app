# JBD BMS Controller

Flutter app for Jiabaida (JBD) / Xiaoxiang battery management systems using the software-board **UART V4** protocol.

The BMS serial port runs at **9600 bps, 8N1**. Typical Bluetooth modules expose that UART over BLE:

| Role | UUID |
| --- | --- |
| Service | `0000ff00-0000-1000-8000-00805f9b34fb` |
| Notify (BMS → app) | `0000ff01-0000-1000-8000-00805f9b34fb` |
| Write (app → BMS) | `0000ff02-0000-1000-8000-00805f9b34fb` |

## Protocol

Host request:

```text
DD  A5/5A  CMD  LEN  DATA...  CK_H  CK_L  77
```

BMS response:

```text
DD  CMD  STATUS  LEN  DATA...  CK_H  CK_L  77
```

- Start byte: `0xDD`
- Stop byte: `0x77`
- Read mode: `0xA5`
- Write mode: `0x5A`
- Checksum: `0x10000 - sum(covered bytes)`, high byte first
- Request checksum covers `CMD + LEN + DATA`
- Response checksum covers `STATUS + LEN + DATA`

Implemented commands:

| Command | Purpose |
| --- | --- |
| `0x03` | Basic info: pack voltage, current, capacity, SOC, MOS, temperatures |
| `0x04` | Cell voltages in mV |
| `0xE1` | MOS control (`00` release, `01` close charge, `02` close discharge, `03` close both) |
| `0xE0` | Remaining capacity in 10 mAh units (factory mode write, used to set / calibrate SOC) |
| `0x00` / `0x01` / `0xFA` | Factory mode and EEPROM / 0xFA parameter read-write |
| Factory reset | UART V4 has no native restore-defaults opcode, so the Parameters tab writes the LFP or NMC default profile for the pack cell count, then re-reads settings |

## Project layout

```text
lib/
  protocol/     Frame build/parse, checksum, UART V4 constants
  models/       BasicInfo, CellVoltages, MosControl, BmsParameters, factory defaults
  services/     BLE transport, permissions, BMS controller
  screens/      Scan, monitor dashboard, and Parameters tab
  widgets/      Pack metrics and cell voltage list
```

## Permissions

Android (`android/app/src/main/AndroidManifest.xml`):

- `BLUETOOTH`, `BLUETOOTH_ADMIN` (Android 11 and below)
- `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT` (Android 12+)
- `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`

iOS (`ios/Runner/Info.plist`):

- `NSBluetoothAlwaysUsageDescription`
- `NSBluetoothPeripheralUsageDescription`
- `NSLocationWhenInUseUsageDescription`

The app requests Bluetooth and location at scan time.

## Run

```bash
flutter pub get
flutter run
```

`flutter_blue_plus` requires a license argument on connect. This project uses `License.nonprofit` for personal / educational use.

## Notes

- BLE notifications can split one UART frame; the assembler waits for `0xDD ... 0x77`.
- Sleeping BMS boards often ignore the first request; the transport retries once after a timeout.
- Parameter reset enters factory mode, writes `0xE3`, then exits with `0x2828`. Some firmware revisions reject `0xE3`; the controller then tries control command `0x0A 03 00`.
