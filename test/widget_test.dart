import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_bms/app.dart';
import 'package:jbd_bms/models/basic_info.dart';
import 'package:jbd_bms/models/bms_parameters.dart';
import 'package:jbd_bms/models/cell_voltages.dart';
import 'package:jbd_bms/models/protection_status.dart';
import 'package:jbd_bms/screens/dashboard_screen.dart';
import 'package:jbd_bms/screens/parameters_screen.dart';
import 'package:jbd_bms/screens/realtime_screen.dart';
import 'package:jbd_bms/services/bms_controller.dart';
import 'package:jbd_bms/services/theme_controller.dart';
import 'package:jbd_bms/services/widget_controller.dart' as widget_sync;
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
    expect(find.text('Auto-Reconnect'), findsOneWidget);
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

  testWidgets('bottom tabs show realtime, parameters, and information', (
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

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          themeController: themeController,
          widgetController: widgetController,
        ),
      ),
    );

    expect(find.text('Real-Time'), findsOneWidget);
    expect(find.text('Parameters'), findsOneWidget);
    expect(find.text('Information'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('Total Volt'), findsOneWidget);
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

    await tester.tap(find.text('Parameters'));
    await tester.pumpAndSettle();

    expect(find.text('UART Read'), findsOneWidget);
    expect(find.text('UART Write'), findsOneWidget);
    expect(find.text('Password & Factory Mode'), findsOneWidget);
    expect(find.text('Battery Chemistry'), findsOneWidget);
    expect(find.text('LFP (3.65V)'), findsOneWidget);
    expect(find.text('NMC (4.20V)'), findsOneWidget);

    controller.uartDirectConnectRequired = true;
    controller.uartBannerDismissed = false;
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('0x84: Rejected. Switch to USB-OTG.'), findsWidgets);
    expect(find.text('Switch to USB-OTG'), findsWidgets);
    controller.uartDirectConnectRequired = false;
    controller.notifyListeners();
    await tester.pumpAndSettle();

    final parametersScrollable = find
        .descendant(
          of: find.byType(ParametersScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Cell Count (4S–24S)'),
      200,
      scrollable: parametersScrollable,
    );
    expect(find.text('Cell Count (4S–24S)'), findsOneWidget);

    final resetButton = find.text('Factory Reset (Restore Defaults)');
    await tester.scrollUntilVisible(
      resetButton,
      300,
      scrollable: parametersScrollable,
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

    final debugLog = find.text('UART Debug Log');
    await tester.scrollUntilVisible(
      debugLog,
      300,
      scrollable: parametersScrollable,
    );
    expect(debugLog, findsOneWidget);

    await tester.tap(find.byTooltip('Panic / Write Report'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Panic / Write Report'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Information'));
    await tester.pumpAndSettle();
    expect(find.text('AA:BB:CC:DD:EE:FF'), findsOneWidget);
    expect(find.text('SP16S'), findsWidgets);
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
