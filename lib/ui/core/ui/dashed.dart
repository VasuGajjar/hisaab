// A dashed rounded outline.
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A 1 dp dashed outline round a rounded rect (Flutter has no dashed border).
class Dashed extends StatelessWidget {
  const Dashed({super.key, required this.child, required this.color, required this.radius});

  final Widget child;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _DashPainter(color, radius), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius);

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(.5);
    final path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(radius, r.shortestSide / 2))));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color || o.radius != radius;
}
