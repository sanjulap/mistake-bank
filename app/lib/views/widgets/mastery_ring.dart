import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Circular progress ring with two arcs: mastered (solid) and still learning
/// (lighter), drawn with a [CustomPainter]. The arcs grow into place when the
/// values change.
class MasteryRing extends StatelessWidget {
  const MasteryRing({
    super.key,
    required this.mastered,
    this.learning = 0,
    required this.color,
    this.size = 72,
    this.strokeWidth = 8,
    this.center,
    this.semanticsLabel,
  });

  /// Fractions of the whole ring, 0 to 1.
  final double mastered;
  final double learning;
  final Color color;
  final double size;
  final double strokeWidth;
  final Widget? center;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 700);

    return Semantics(
      label: semanticsLabel ?? '${(mastered * 100).round()}% mastered',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => CustomPaint(
          size: Size.square(size),
          painter: _MasteryRingPainter(
            mastered: mastered.clamp(0, 1) * t,
            learning: learning.clamp(0, 1) * t,
            color: color,
            trackColor: track,
            strokeWidth: strokeWidth,
          ),
          child: child,
        ),
        child: SizedBox.square(dimension: size, child: Center(child: center)),
      ),
    );
  }
}

class _MasteryRingPainter extends CustomPainter {
  const _MasteryRingPainter({
    required this.mastered,
    required this.learning,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double mastered;
  final double learning;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  static const double _start = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (math.min(size.width, size.height) - strokeWidth) / 2,
    );
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, math.pi * 2, false, stroke(trackColor));

    final masteredSweep = mastered * math.pi * 2;
    final learningSweep = math.min(learning, 1 - mastered) * math.pi * 2;

    // Learning is drawn first, continuing from where mastered ends, so the
    // round cap of the mastered arc sits on top of it.
    if (learningSweep > 0) {
      canvas.drawArc(rect, _start + masteredSweep, learningSweep, false, stroke(color.withValues(alpha: 0.35)));
    }
    if (masteredSweep > 0) {
      canvas.drawArc(rect, _start, masteredSweep, false, stroke(color));
    }
  }

  @override
  bool shouldRepaint(_MasteryRingPainter old) =>
      old.mastered != mastered ||
      old.learning != learning ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}
