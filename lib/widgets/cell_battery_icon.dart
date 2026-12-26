import 'package:flutter/material.dart';

import '../theme/ph_colors.dart';

/// Fill color for a chemistry-aware cell battery: green, amber, then red.
Color cellFillColor(double fill) {
  if (fill >= 0.60) return PhColors.emerald;
  if (fill >= 0.25) return PhColors.amber;
  return PhColors.coral;
}

/// Mini vertical battery whose fill matches a cell's chemistry window.
class CellBatteryIcon extends StatelessWidget {
  const CellBatteryIcon({
    super.key,
    required this.fill,
    required this.color,
    this.width = 22,
    this.height = 40,
  });

  final double fill;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _CellBatteryPainter(
          fill: fill.clamp(0.0, 1.0),
          color: color,
          track: Theme.of(context).colorScheme.outline,
          body: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class _CellBatteryPainter extends CustomPainter {
  const _CellBatteryPainter({
    required this.fill,
    required this.color,
    required this.track,
    required this.body,
  });

  final double fill;
  final Color color;
  final Color track;
  final Color body;

  @override
  void paint(Canvas canvas, Size size) {
    final capHeight = size.height * 0.10;
    final capWidth = size.width * 0.42;
    final capRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, capHeight / 2),
        width: capWidth,
        height: capHeight,
      ),
      const Radius.circular(1.5),
    );
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.8, capHeight, size.width - 1.6, size.height - capHeight),
      const Radius.circular(4),
    );

    canvas.drawRRect(capRect, Paint()..color = track);
    canvas.drawRRect(bodyRect, Paint()..color = body);
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    if (fill <= 0) return;

    final inset = 2.6;
    final inner = Rect.fromLTWH(
      bodyRect.left + inset,
      bodyRect.top + inset,
      bodyRect.width - inset * 2,
      bodyRect.height - inset * 2,
    );
    final fillHeight = inner.height * fill;
    final fillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        inner.left,
        inner.bottom - fillHeight,
        inner.width,
        fillHeight,
      ),
      const Radius.circular(2),
    );
    canvas.drawRRect(fillRect, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CellBatteryPainter oldDelegate) {
    return oldDelegate.fill != fill ||
        oldDelegate.color != color ||
        oldDelegate.track != track ||
        oldDelegate.body != body;
  }
}
