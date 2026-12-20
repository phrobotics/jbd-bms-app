import 'package:flutter/material.dart';

import 'screens/scan_screen.dart';
import 'services/bms_controller.dart';
import 'widgets/phone_shell.dart';

class JbdBmsApp extends StatefulWidget {
  const JbdBmsApp({super.key, this.controller});

  final BmsController? controller;

  @override
  State<JbdBmsApp> createState() => _JbdBmsAppState();
}

class _JbdBmsAppState extends State<JbdBmsApp> {
  late final BmsController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? BmsController();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1F8A4C);
    return MaterialApp(
      title: 'JBD BMS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF101418),
      ),
      builder: (context, child) => PhoneShell(child: child ?? const SizedBox()),
      home: ScanScreen(controller: _controller),
    );
  }
}
