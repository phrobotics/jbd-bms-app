import 'package:flutter/material.dart';

import 'app_identity.dart';
import 'screens/scan_screen.dart';
import 'services/bms_controller.dart';
import 'services/theme_controller.dart';
import 'services/widget_controller.dart';
import 'widgets/phone_shell.dart';

class JbdBmsApp extends StatefulWidget {
  const JbdBmsApp({
    super.key,
    this.controller,
    this.themeController,
    this.widgetController,
  });

  final BmsController? controller;
  final ThemeController? themeController;
  final WidgetController? widgetController;

  @override
  State<JbdBmsApp> createState() => _JbdBmsAppState();
}

class _JbdBmsAppState extends State<JbdBmsApp> {
  late final BmsController _controller;
  late final ThemeController _themeController;
  late final WidgetController _widgetController;
  late final bool _ownsController;
  late final bool _ownsThemeController;
  late final bool _ownsWidgetController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ownsThemeController = widget.themeController == null;
    _ownsWidgetController = widget.widgetController == null;
    _widgetController = widget.widgetController ?? WidgetController();
    _controller =
        widget.controller ?? BmsController(widgets: _widgetController);
    _controller.widgets ??= _widgetController;
    _themeController = widget.themeController ?? ThemeController();
    _widgetController.refreshBms = () async {
      if (_controller.isConnected) {
        await _controller.refresh();
      } else {
        await _widgetController.publishDisconnected();
      }
    };
    _controller.initialize();
    if (_ownsThemeController) {
      _themeController.load();
    }
    if (_ownsWidgetController) {
      _widgetController.load();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    if (_ownsWidgetController) {
      _widgetController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1F8A4C);
    return AnimatedBuilder(
      animation: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: AppIdentity.name,
          debugShowCheckedModeBanner: false,
          themeMode: _themeController.themeMode,
          theme: _theme(seed, Brightness.light, const Color(0xFFF4F7F5)),
          darkTheme: _theme(seed, Brightness.dark, const Color(0xFF0C1014)),
          builder: (context, child) =>
              PhoneShell(child: child ?? const SizedBox()),
          home: ScanScreen(
            controller: _controller,
            themeController: _themeController,
            widgetController: _widgetController,
          ),
        );
      },
    );
  }

  ThemeData _theme(Color seed, Brightness brightness, Color scaffold) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final dark = brightness == Brightness.dark;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scaffold,
      cardTheme: CardThemeData(
        elevation: 0,
        color: dark ? const Color(0xFF171C22) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: dark ? Colors.white : scheme.onSurface,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
