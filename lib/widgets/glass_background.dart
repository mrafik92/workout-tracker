import 'package:flutter/material.dart';

/// Screen background. Dark is flat charcoal with nothing painted on it.
/// Light keeps a subtle ambient glow in the upper part of the screen.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.brightness == Brightness.dark) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        painter: _GlowPainter(theme.colorScheme.primary),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final Color primary;
  const _GlowPainter(this.primary);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.28),
      width: size.width * 1.4,
      height: size.height * 0.55,
    );
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          primary.withValues(alpha: 0.13),
          primary.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 1.0],
      ).createShader(rect);
    canvas.drawOval(rect, paint);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.primary != primary;
}
