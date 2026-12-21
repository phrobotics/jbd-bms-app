import 'package:flutter/material.dart';

import 'app.dart';
import 'services/theme_controller.dart';
import 'services/widget_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  final widgetController = WidgetController();
  await themeController.load();
  await widgetController.load();
  runApp(
    JbdBmsApp(
      themeController: themeController,
      widgetController: widgetController,
    ),
  );
}
