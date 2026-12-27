import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_bms/app.dart';
import 'package:jbd_bms/models/basic_info.dart';
import 'package:jbd_bms/models/bms_qr_code.dart';
import 'package:jbd_bms/models/bms_parameters.dart';
import 'package:jbd_bms/models/cell_voltages.dart';
import 'package:jbd_bms/models/protection_status.dart';
import 'package:jbd_bms/screens/dashboard_screen.dart';
import 'package:jbd_bms/screens/parameters_screen.dart';
import 'package:jbd_bms/screens/realtime_screen.dart';
import 'package:jbd_bms/screens/service_logs_screen.dart';
import 'package:jbd_bms/services/bms_controller.dart';
import 'package:jbd_bms/services/plan_controller.dart';
import 'package:jbd_bms/services/theme_controller.dart';
import 'package:jbd_bms/services/widget_controller.dart' as widget_sync;
import 'package:jbd_bms/widgets/upgrade_pro.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows PH B Pack scan screen', (WidgetTester tester) async {
    final controller = BmsController();
    await tester.pumpWidget(JbdBmsApp(controller: controller));

    expect(find.text('PH B Pack'), findsOneWidget);
    expect(find.textContaining('9600 bps'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Scan QR'), findsOneWidget);
    expect(find.text('Auto-Reconnect'), findsOneWidget);
    expect(find.text('Bluetooth (BLE)'), findsOneWidget);
    expect(find.text('USB (OTG)'), findsOneWidget);
    expect(find.text('Clear BMS Password'), findsNothing);
    expect(find.text('Unlock Pro'), findsNothing);
  });

  testWidgets('scanned BMS stays visible with retry when it is not in range', (
    WidgetTester tester,
  ) async {
    final controller = BmsController()
      ..scannedQr = BmsQrCode.parse('MAC:A4-C1-38-12-34-56');
    await tester.pumpWidget(JbdBmsApp(controller: controller));
    await tester.pump();

    expect(find.byKey(const Key('scanned_bms_card')), findsOneWidget);
    expect(find.text('A4:C1:38:12:34:56'), findsWidgets);
    expect(find.text('Disconnected'), findsWidgets);
    expect(find.text('Device not in range — Tap Retry'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Unlock Pro'), findsNothing);
  });

  testWidgets('settings dark mode switch is saved for the next launch', (
    WidgetTester tester,
  ) async {
    final themeController = ThemeController();
    await themeController.load();
    await tester.pumpWidget(
      JbdBmsApp(controller: BmsController(), themeController: themeController),
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Pro Plan Preview (Test)'), findsOneWidget);
    expect(themeController.isDarkMode, isTrue);

    await tester.tap(find.byKey(const Key('dark_mode_switch')));
    await tester.pumpAndSettle();
    expect(themeController.isDarkMode, isFalse);

    await tester.scrollUntilVisible(
      find.text('Home Screen Widget'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Home Screen Widget'), findsOneWidget);
    expect(find.text('Pin to Home Screen'), findsOneWidget);
    expect(find.text('Auto-Reconnect'), findsWidgets);

    final restored = ThemeController();
    await restored.load();
    expect(restored.isDarkMode, isFalse);
  });

  testWidgets('bottom tabs show monitor, settings, and service logs', (
    WidgetTester tester,
  ) async {
    final controller = BmsController()
      ..basicInfo = _sampleInfo()
      ..parameters = BmsParameters.fromRegisterMap(_sampleRegisters())
      ..draftParameters = BmsParameters.fromRegisterMap(_sampleRegisters())
      ..cellVoltages = CellVoltages(List<int>.filled(16, 3320))
      ..deviceName = 'JBD-TEST'
      ..macAddress = 'AA:BB:CC:DD:EE:FF'
      ..hardwareVersion = 'SP16S';
    final themeController = ThemeController();
    final widgetController = widget_sync.WidgetController();
    final planController = PlanController();
    await planController.setProPreview(true);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          themeController: themeController,
          widgetController: widgetController,
          planController: planController,
        ),
      ),
    );

    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Service & Logs'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('PACK VOLTAGE'), findsOneWidget);
    await tester.ensureVisible(find.text('CHG'));
    await tester.pumpAndSettle();
    expect(find.text('CHG'), findsOneWidget);
    expect(find.text('DSG'), findsOneWidget);
    expect(find.text('Discharge Ah Calculator'), findsNothing);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Charge MOSFET'), findsOneWidget);
    expect(find.bySemanticsLabel('Discharge MOSFET'), findsOneWidget);
    semantics.dispose();

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Change MOSFET state?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Calculate Discharging (Ah Test)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calculate_discharging_switch')));
    await tester.pumpAndSettle();
    expect(controller.ahTest.enabled, isTrue);

    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();

    final monitorScrollable = find
        .descendant(
          of: find.byType(RealtimeScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Discharge Ah Calculator'),
      200,
      scrollable: monitorScrollable,
    );
    expect(find.text('Discharge Ah Calculator'), findsOneWidget);
    expect(find.text('0.00 Ah'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('00:00:00'), findsOneWidget);
    final pauseButton = find.byKey(const Key('ah_test_pause'));
    await tester.ensureVisible(pauseButton);
    await tester.pumpAndSettle();
    await tester.tap(pauseButton);
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    final ahResetButton = find.byKey(const Key('ah_test_reset'));
    await tester.ensureVisible(ahResetButton);
    await tester.pumpAndSettle();
    await tester.tap(ahResetButton);
    await tester.pump();
    expect(find.text('0.00 Ah'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Normal'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(RealtimeScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Cell Delta'), findsOneWidget);
    expect(find.text('C1'), findsOneWidget);
    expect(find.text('3.320V'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Pro Plan Preview (Test)'), findsOneWidget);
    expect(find.text('Calculate Discharging (Ah Test)'), findsOneWidget);
    expect(find.text('Battery & Chemistry Profile'), findsOneWidget);
    expect(find.text('LFP (3.65V)'), findsOneWidget);
    expect(find.text('NMC (4.20V)'), findsOneWidget);

    final settingsScrollable = find
        .descendant(
          of: find.byType(ParametersScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('SOC Calibration'),
      200,
      scrollable: settingsScrollable,
    );
    expect(find.text('SOC Calibration'), findsOneWidget);
    expect(find.text('Set / Calibrate SOC'), findsOneWidget);

    final socButton = find.byKey(const Key('soc_set_calibrate_button'));
    await tester.ensureVisible(socButton);
    await tester.pumpAndSettle();
    await tester.tap(socButton);
    await tester.pumpAndSettle();
    expect(find.text('Current RSOC'), findsOneWidget);
    expect(find.text('Remaining capacity'), findsOneWidget);
    expect(find.text('Nominal / rated capacity'), findsOneWidget);
    expect(find.text('Sync 100% Full'), findsOneWidget);
    Navigator.of(tester.element(find.text('Current RSOC'))).pop();
    await tester.pumpAndSettle();

    final settingsScrollableAfterSheet = find
        .descendant(
          of: find.byType(ParametersScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Cell Count (4S–24S)'),
      -200,
      scrollable: settingsScrollableAfterSheet,
    );
    expect(find.text('Cell Count (4S–24S)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('UART Read'),
      200,
      scrollable: settingsScrollable,
    );
    expect(find.text('UART Read'), findsOneWidget);
    expect(find.text('UART Write'), findsOneWidget);
    expect(find.text('Voltage & Current Protections'), findsOneWidget);

    await tester.tap(find.text('Service & Logs'));
    await tester.pumpAndSettle();

    expect(find.text('BMS Password'), findsOneWidget);
    expect(find.text('Clear BMS Password'), findsOneWidget);
    expect(
      find.text(
        'Switch to USB (OTG) on the home screen to clear BMS password.',
      ),
      findsOneWidget,
    );
    final clearButton = tester.widget<OutlinedButton>(
      find.byKey(const Key('clear_bms_password_button')),
    );
    expect(clearButton.onPressed, isNull);
    expect(find.text('Password & Factory Mode'), findsOneWidget);

    controller.uartDirectConnectRequired = true;
    controller.uartBannerDismissed = false;
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('0x84: Rejected. Switch to USB-OTG.'), findsWidgets);
    expect(find.text('Switch to USB-OTG'), findsWidgets);
    controller.uartDirectConnectRequired = false;
    controller.notifyListeners();
    await tester.pumpAndSettle();

    final serviceScrollable = find
        .descendant(
          of: find.byType(ServiceLogsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    final resetButton = find.text('Factory Reset (Restore Defaults)');
    await tester.scrollUntilVisible(
      resetButton,
      300,
      scrollable: serviceScrollable,
    );
    await tester.ensureVisible(resetButton);
    await tester.pumpAndSettle();
    expect(resetButton, findsOneWidget);
    expect(
      find.text(
        'Resets all modified BMS settings back to original company default values.',
      ),
      findsOneWidget,
    );

    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    expect(find.text('Factory Reset BMS?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Reset to Factory Default'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('TX/RX Hex Log'),
      300,
      scrollable: serviceScrollable,
    );
    expect(find.text('TX/RX Hex Log'), findsOneWidget);
    expect(find.text('Copy Logs'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('AA:BB:CC:DD:EE:FF'),
      300,
      scrollable: serviceScrollable,
    );
    expect(find.text('AA:BB:CC:DD:EE:FF'), findsOneWidget);
    expect(find.text('SP16S'), findsWidgets);

    await controller.ahTest.setEnabled(false);
  });

  testWidgets('free customer view hides pro tools until preview is enabled', (
    WidgetTester tester,
  ) async {
    final controller = BmsController()
      ..basicInfo = _sampleInfo()
      ..parameters = BmsParameters.fromRegisterMap(_sampleRegisters())
      ..draftParameters = BmsParameters.fromRegisterMap(_sampleRegisters())
      ..cellVoltages = CellVoltages(List<int>.filled(16, 3320))
      ..deviceName = 'JBD-TEST'
      ..macAddress = 'AA:BB:CC:DD:EE:FF'
      ..hardwareVersion = 'SP16S';
    final themeController = ThemeController();
    final widgetController = widget_sync.WidgetController();
    final planController = PlanController();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          themeController: themeController,
          widgetController: widgetController,
          planController: planController,
        ),
      ),
    );

    expect(find.text('80%'), findsOneWidget);
    expect(find.text('PACK VOLTAGE'), findsOneWidget);
    expect(find.text('CURRENT'), findsOneWidget);
    expect(find.text('POWER'), findsOneWidget);
    expect(find.text(upgradeProMessage), findsOneWidget);
    expect(find.text('CHG'), findsNothing);
    expect(find.text('DSG'), findsNothing);
    expect(find.text('Discharge Ah Calculator'), findsNothing);
    expect(find.text('Cell Voltages'), findsNothing);

    final upgradeButton = find.byKey(const Key('upgrade_to_pro_button'));
    await tester.ensureVisible(upgradeButton);
    await tester.pumpAndSettle();
    await tester.tap(upgradeButton);
    await tester.pumpAndSettle();
    expect(find.text('PH B Pack Pro'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pro_plan_card')));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Pro'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('pro_password_field')),
      'wrong',
    );
    await tester.tap(find.byKey(const Key('pro_password_unlock')));
    await tester.pumpAndSettle();
    expect(find.text('Invalid password. Please try again.'), findsOneWidget);
    expect(planController.isPro, isFalse);
    await tester.enterText(
      find.byKey(const Key('pro_password_field')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('pro_password_unlock')));
    await tester.pumpAndSettle();
    expect(planController.isPro, isTrue);
    expect(find.text('CHG'), findsOneWidget);

    await planController.setProPreview(false);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Service & Logs'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Pro'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('TX/RX Hex Log'), findsNothing);
    expect(find.text('BMS Password'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Pro Plan Preview (Test)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pro_plan_preview_switch')));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Pro'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pro_password_field')), '0000');
    await tester.tap(find.byKey(const Key('pro_password_unlock')));
    await tester.pumpAndSettle();
    expect(planController.isPro, isTrue);
    expect(find.text('Lock Pro'), findsOneWidget);

    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();
    expect(find.text('CHG'), findsOneWidget);
    expect(find.text('DSG'), findsOneWidget);
    expect(find.text(upgradeProMessage), findsNothing);

    await tester.tap(find.text('Service & Logs'));
    await tester.pumpAndSettle();
    expect(find.text('BMS Password'), findsOneWidget);
    expect(find.text(upgradeProMessage), findsNothing);
  });
}

BasicInfo _sampleInfo() {
  return const BasicInfo(
    packVoltageV: 53.2,
    currentA: 0,
    residualCapacityAh: 80,
    nominalCapacityAh: 100,
    cycles: 12,
    manufactureDate: null,
    balanceBits: 0,
    protection: ProtectionStatus(0),
    softwareVersion: '1.0',
    socPercent: 80,
    chargeMosOn: true,
    dischargeMosOn: true,
    cellCount: 16,
    temperaturesC: [25.0, 24.5, 24.8],
  );
}

Map<int, int> _sampleRegisters() {
  return {
    0x10: 10000,
    0x11: 10000,
    0x12: 3600,
    0x13: 2700,
    0x18: 3281,
    0x19: 3231,
    0x1A: 2731,
    0x1B: 2781,
    0x1C: 3431,
    0x1D: 3331,
    0x1E: 2531,
    0x1F: 2631,
    0x20: 5840,
    0x21: 5600,
    0x22: 4000,
    0x23: 4480,
    0x24: 3650,
    0x25: 3500,
    0x26: 2500,
    0x27: 2800,
    0x28: 3000,
    0x29: 0x10000 - 3000,
    0x2A: 3400,
    0x2B: 20,
    0x2C: 10,
    0x2D: 0x000C,
    0x2E: 0x0003,
    0x2F: 16,
  };
}
