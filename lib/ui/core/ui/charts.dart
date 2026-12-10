// Charts. Every chart carries its numbers as text.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/utils/format.dart';

/// A dashed horizontal line: chart averages.
class _HDashPainter extends CustomPainter {
  _HDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 3, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_HDashPainter o) => o.color != color;
}

/// Vertical bars with their values on top, labels under, and a dashed
/// average line, keyed under the chart with [avgLabel]. [hi]: the bar for
/// "now", in accent.
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.bars, this.hi, this.avgLabel});
  final List<(String label, int value)> bars;
  final int? hi;
  final String? avgLabel;
  static const height = 200.0;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final max = bars.fold(1, (m, b) => math.max(m, b.$2));
    final shown = bars.where((b) => b.$2 > 0).toList();
    final avg = bars.isEmpty ? 0.0 : bars.fold(0, (s, b) => s + b.$2) / bars.length;
    const top = 18.0, foot = 20.0; // value labels above, day labels below
    final plot = height - top - foot;
    final many = bars.length > 16;
    return Semantics(
      label: [for (final b in shown) '${b.$1}: ${rupees(b.$2, dec: false)}', ?avgLabel].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: height, child: _bars(hc, max, avg, plot, top, foot, many)),
            if (avgLabel != null && avg > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  spacing: 6,
                  children: [
                    CustomPaint(painter: _HDashPainter(hc.muted), size: const Size(16, 1)),
                    Text(avgLabel!, style: T.s.merge(T.num).copyWith(color: hc.muted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bars(HisaabColors hc, int max, double avg, double plot, double top, double foot, bool many) => Stack(
    children: [
      if (avg > 0) ...[
        Positioned(
          left: 0,
          right: 0,
          bottom: foot + plot * avg / max,
          child: CustomPaint(painter: _HDashPainter(hc.faint), size: const Size(double.infinity, 1)),
        ),
      ],
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: many ? 2 : 6,
        children: [
          for (final (i, (label, v)) in bars.indexed)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    height: top,
                    child: many
                        ? null
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(kShort(v), style: T.num.copyWith(fontSize: 10, color: hc.faint)),
                          ),
                  ),
                  Container(
                    height: math.max(2, plot * v / max),
                    decoration: BoxDecoration(
                      color: v == 0 ? hc.fill : (i == hi ? hc.accent : hc.ink),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(2)),
                    ),
                  ),
                  SizedBox(
                    height: foot,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: T.num.copyWith(
                            fontSize: 11,
                            height: 14 / 11,
                            fontWeight: i == hi ? FontWeight.w600 : FontWeight.w400,
                            color: i == hi ? hc.ink : hc.faint,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

/// Two lines, money out (ink) and in (green), over the same months.
class InOutChart extends StatelessWidget {
  const InOutChart({super.key, required this.out, required this.inn});
  final List<int> out, inn;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 190,
      width: double.infinity,
      child: CustomPaint(painter: _LinePainter(out, inn, context.hc.ink, context.hc.down, context.hc.line)),
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.out, this.inn, this.outColor, this.inColor, this.grid);
  final List<int> out, inn;
  final Color outColor, inColor, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final max = [...out, ...inn, 1].reduce(math.max) * 1.1;
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height - 4 - (size.height - 8) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    void line(List<int> vs, Color c) {
      if (vs.isEmpty) return;
      final p = Path();
      for (final (i, v) in vs.indexed) {
        final x = vs.length == 1 ? size.width / 2 : size.width * i / (vs.length - 1);
        final y = size.height - 4 - (size.height - 8) * v / max;
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      canvas.drawPath(
        p,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      final last = vs.length == 1 ? size.width / 2 : size.width;
      canvas.drawCircle(Offset(last, size.height - 4 - (size.height - 8) * vs.last / max), 3.5, Paint()..color = c);
    }

    line(inn, inColor);
    line(out, outColor);
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.out != out || o.inn != inn || o.outColor != outColor;
}

/// A ring of shares, each in its colour, with a label in the middle.
class Donut extends StatelessWidget {
  const Donut({super.key, required this.parts, required this.center});
  final List<(Color, int)> parts;
  final Widget center;
  static const size = 180.0;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(
          child: CustomPaint(size: Size.square(size), painter: _DonutPainter(parts, context.hc.fill)),
        ),
        center,
      ],
    ),
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.track);
  final List<(Color, int)> parts;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 18 / 132;
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - stroke / 2 - 4);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final total = parts.fold(0, (s, p) => s + p.$2);
    if (total == 0) return;
    final gap = parts.where((p) => p.$2 > 0).length > 1 ? .03 : 0.0;
    var a = -math.pi / 2;
    for (final (c, v) in parts) {
      if (v <= 0) continue;
      final sweep = math.pi * 2 * v / total;
      canvas.drawArc(
        r,
        a + gap / 2,
        math.max(0.001, sweep - gap),
        false,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.parts != parts || o.track != track;
}
