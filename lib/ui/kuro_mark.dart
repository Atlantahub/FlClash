import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

class KuroMark extends StatelessWidget {
  const KuroMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    return Semantics(
      excludeSemantics: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _TrackerDotRingPainter(dark: dark),
      ),
    );
  }
}

class _TrackerDotRingPainter extends CustomPainter {
  const _TrackerDotRingPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final bgPaint = Paint()
      ..color = dark ? const Color(0xFF252824) : const Color(0xFF141514);
    canvas.drawCircle(center, radius, bgPaint);

    final ringRadius = radius * 0.54;
    final baseDotRadius = radius * 0.088;
    final whitePaint = Paint()..color = const Color(0xFFF7F7F4);
    final accentPaint = Paint()..color = const Color(0xFF65CF74);

    for (var i = 0; i < 8; i++) {
      final angle = -math.pi / 2 + i * (math.pi / 4);
      final offset = Offset(
        center.dx + math.cos(angle) * ringRadius,
        center.dy + math.sin(angle) * ringRadius,
      );
      final isAccent = i == 2;
      canvas.drawCircle(
        offset,
        isAccent ? baseDotRadius * 1.22 : baseDotRadius,
        isAccent ? accentPaint : whitePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrackerDotRingPainter oldDelegate) {
    return oldDelegate.dark != dark;
  }
}
