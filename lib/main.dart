import 'package:flutter/material.dart';

import 'app.dart';
import 'services/plan_controller.dart';
import 'services/theme_controller.dart';
import 'services/widget_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  final widgetController = WidgetController();
  final planController = PlanController();
  await themeController.load();
  await widgetController.load();
  await planController.load();
  runApp(
    JbdBmsApp(
      themeController: themeController,
      widgetController: widgetController,
      planController: planController,
    ),
  );
}
