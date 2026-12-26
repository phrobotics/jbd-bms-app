import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

import 'app_identity.dart';
import 'screens/scan_screen.dart';
import 'services/bms_controller.dart';
import 'services/plan_controller.dart';
import 'services/theme_controller.dart';
import 'services/widget_controller.dart';
import 'theme/ph_theme.dart';
import 'widgets/phone_shell.dart';

class JbdBmsApp extends StatefulWidget {
  const JbdBmsApp({
    super.key,
    this.controller,
    this.themeController,
    this.widgetController,
    this.planController,
  });

  final BmsController? controller;
  final ThemeController? themeController;
  final WidgetController? widgetController;
  final PlanController? planController;

  @override
  State<JbdBmsApp> createState() => _JbdBmsAppState();
}

class _JbdBmsAppState extends State<JbdBmsApp> {
  late final BmsController _controller;
  late final ThemeController _themeController;
  late final WidgetController _widgetController;
  late final PlanController _planController;
  late final bool _ownsController;
  late final bool _ownsThemeController;
  late final bool _ownsWidgetController;
  late final bool _ownsPlanController;
  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ownsThemeController = widget.themeController == null;
    _ownsWidgetController = widget.widgetController == null;
    _ownsPlanController = widget.planController == null;
    _widgetController = widget.widgetController ?? WidgetController();
    _planController = widget.planController ?? PlanController();
    _controller =
        widget.controller ?? BmsController(widgets: _widgetController);
    _controller.widgets ??= _widgetController;
    _themeController = widget.themeController ?? ThemeController();
    _widgetController.refreshBms = () async {
      if (_controller.isConnected) {
        await _controller.refresh();
      } else if (_controller.reconnecting) {
        await _controller.tryReconnectNow();
      } else {
        await _widgetController.publishDisconnected();
      }
    };
    _controller.initialize();
    unawaited(_listenForWidgetLaunch());
    if (_ownsThemeController) {
      _themeController.load();
    }
    if (_ownsWidgetController) {
      _widgetController.load();
    }
    if (_ownsPlanController) {
      _planController.load();
    }
  }

  Future<void> _listenForWidgetLaunch() async {
    if (kIsWeb) return;
    try {
      final launched = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (launched != null) {
        _controller.requestOpenRealtime();
      }
      _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
        if (uri != null) {
          _controller.requestOpenRealtime();
        }
      });
    } catch (_) {
      // Widget launch detection is unavailable in tests and desktop builds.
    }
  }

  @override
  void dispose() {
    _widgetClickSub?.cancel();
    if (_ownsController) {
      _controller.dispose();
    }
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    if (_ownsWidgetController) {
      _widgetController.dispose();
    }
    if (_ownsPlanController) {
      _planController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_themeController, _planController]),
      builder: (context, _) {
        return MaterialApp(
          title: AppIdentity.name,
          debugShowCheckedModeBanner: false,
          themeMode: _themeController.themeMode,
          theme: buildPhTheme(brightness: Brightness.light),
          darkTheme: buildPhTheme(brightness: Brightness.dark),
          builder: (context, child) =>
              PhoneShell(child: child ?? const SizedBox()),
          home: ScanScreen(
            controller: _controller,
            themeController: _themeController,
            widgetController: _widgetController,
            planController: _planController,
          ),
        );
      },
    );
  }
}
