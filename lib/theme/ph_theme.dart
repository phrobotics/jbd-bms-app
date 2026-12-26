import 'package:flutter/material.dart';

import 'ph_colors.dart';

const phTabularFigures = [FontFeature.tabularFigures()];

TextStyle phTabular(TextStyle? style) {
  return (style ?? const TextStyle()).copyWith(fontFeatures: phTabularFigures);
}

ThemeData buildPhTheme({required Brightness brightness}) {
  final dark = brightness == Brightness.dark;
  final background = dark ? PhColors.background : PhColors.lightBackground;
  final surface = dark ? PhColors.surface : PhColors.lightSurface;
  final hairline = dark ? PhColors.hairline : PhColors.lightHairline;
  final text = dark ? PhColors.text : PhColors.lightText;
  final muted = dark ? PhColors.muted : PhColors.lightMuted;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: PhColors.emerald,
    onPrimary: const Color(0xFF052E16),
    secondary: PhColors.cyan,
    onSecondary: const Color(0xFF082F49),
    tertiary: PhColors.amber,
    onTertiary: const Color(0xFF451A03),
    error: PhColors.coral,
    onError: Colors.white,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: muted,
    outline: hairline,
    outlineVariant: hairline,
    surfaceContainerHighest: dark
        ? const Color(0xFF1B2129)
        : const Color(0xFFE8EEEA),
    errorContainer: dark ? const Color(0xFF3F1515) : const Color(0xFFFEE2E2),
    onErrorContainer: dark ? const Color(0xFFFECACA) : const Color(0xFF7F1D1D),
  );

  final baseText = dark
      ? Typography.material2021(platform: TargetPlatform.android).white
      : Typography.material2021(platform: TargetPlatform.android).black;

  TextStyle tabularize(TextStyle? style, {Color? color}) {
    return phTabular(style).copyWith(color: color ?? text);
  }

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    canvasColor: background,
    dividerColor: hairline,
    textTheme: baseText.copyWith(
      displaySmall: tabularize(
        baseText.displaySmall,
      ).copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
      headlineMedium: tabularize(baseText.headlineMedium),
      titleLarge: tabularize(
        baseText.titleLarge,
      ).copyWith(fontWeight: FontWeight.w700),
      titleMedium: tabularize(
        baseText.titleMedium,
      ).copyWith(fontWeight: FontWeight.w700),
      titleSmall: tabularize(
        baseText.titleSmall,
      ).copyWith(fontWeight: FontWeight.w700, color: text),
      bodyLarge: tabularize(baseText.bodyLarge),
      bodyMedium: tabularize(baseText.bodyMedium, color: muted),
      bodySmall: tabularize(baseText.bodySmall, color: muted),
      labelLarge: tabularize(baseText.labelLarge),
      labelMedium: tabularize(baseText.labelMedium, color: muted),
      labelSmall: tabularize(
        baseText.labelSmall,
        color: muted,
      ).copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: hairline),
      ),
    ),
    dividerTheme: DividerThemeData(color: hairline, space: 1, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surface,
      contentTextStyle: TextStyle(color: text),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hairline),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 70,
      backgroundColor: surface,
      indicatorColor: PhColors.emerald.withValues(alpha: 0.16),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        backgroundColor: PhColors.emerald,
        foregroundColor: const Color(0xFF052E16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        foregroundColor: text,
        side: BorderSide(color: hairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: PhColors.emerald,
      foregroundColor: Color(0xFF052E16),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return PhColors.emerald;
        return muted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return PhColors.emerald.withValues(alpha: 0.35);
        }
        return hairline;
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF10141A) : const Color(0xFFF8FAF9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PhColors.emerald),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? const Color(0xFF1B2129) : const Color(0xFFE8EEEA),
      side: BorderSide(color: hairline),
      labelStyle: TextStyle(color: text, fontFeatures: phTabularFigures),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return dark ? const Color(0xFF052E16) : Colors.white;
          }
          return muted;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return PhColors.emerald;
          return surface;
        }),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: PhColors.emerald,
      thumbColor: PhColors.emerald,
      inactiveTrackColor: hairline,
      overlayColor: PhColors.emerald.withValues(alpha: 0.12),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: hairline),
      ),
    ),
  );
}
