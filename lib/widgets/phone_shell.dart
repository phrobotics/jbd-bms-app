import 'package:flutter/material.dart';

import '../theme/ph_colors.dart';

/// Centers a phone-width column on desktop and Chrome while remaining
/// full-bleed on a real handset.
class PhoneShell extends StatelessWidget {
  const PhoneShell({super.key, required this.child});

  static const double maxWidth = 430;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? const Color(0xFF07090B) : PhColors.lightBackground,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth > maxWidth
              ? maxWidth
              : constraints.maxWidth;
          return Center(
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: child,
            ),
          );
        },
      ),
    );
  }
}
