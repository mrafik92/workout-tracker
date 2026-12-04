import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Soft streaks of light in the accent (and a neighbouring hue) sweeping
/// across the top of a screen, fading out downwards. Painted behind the
/// Today screen on the black background only; never behind text that
/// isn't on a card or the header.
class AccentBackdrop extends StatelessWidget {
  const AccentBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    final neighbour = _neighbourOf(accent);
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: [0.6, 1],
        ).createShader(rect),
        child: CustomPaint(
          painter: _StreakPainter(accent: accent, neighbour: neighbour),
          size: Size.infinite,
        ),
      ),
    );
  }
}

/// The faint wash the [AccentBackdrop]'s light leaves on the rest of the
/// screen: the neighbouring hue on the left fading to the accent on the
/// right, a few percent over the black ground. Fill the screen with it
/// behind the content.
class AccentGroundTint extends StatelessWidget {
  const AccentGroundTint({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              _neighbourOf(accent).withValues(alpha: 0.05),
              accent.withValues(alpha: 0.07),
            ],
          ),
        ),
      ),
    );
  }
}

Color _neighbourOf(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  return hsl
      .withHue((hsl.hue + 55) % 360)
      .withSaturation(math.min(1, hsl.saturation))
      .toColor();
}

class _StreakPainter extends CustomPainter {
  _StreakPainter({required this.accent, required this.neighbour});

  final Color accent;
  final Color neighbour;

  Path _sweep(Size s, double startY, double endY, double bend) {
    final w = s.width;
    final h = s.height;
    return Path()
      ..moveTo(-0.15 * w, startY * h)
      ..cubicTo(
        0.25 * w,
        (startY - bend) * h,
        0.6 * w,
        (endY + bend) * h,
        1.15 * w,
        endY * h,
      );
  }

  void _band(Canvas canvas, Path path, Color color, double width, double blur) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    // Wide, soft glows sweeping down from the top left across the header.
    _band(
      canvas,
      _sweep(size, 0.18, 0.72, -0.22),
      neighbour.withValues(alpha: 0.28),
      h * 0.26,
      44,
    );
    _band(
      canvas,
      _sweep(size, 0.3, 0.82, -0.2),
      accent.withValues(alpha: 0.36),
      h * 0.2,
      36,
    );
    // Thin, brighter streaks riding on them.
    _band(
      canvas,
      _sweep(size, 0.2, 0.74, -0.22),
      neighbour.withValues(alpha: 0.7),
      2.5,
      1.5,
    );
    _band(
      canvas,
      _sweep(size, 0.28, 0.8, -0.2),
      accent.withValues(alpha: 0.9),
      3,
      2,
    );
    _band(
      canvas,
      _sweep(size, 0.36, 0.88, -0.18),
      accent.withValues(alpha: 0.45),
      1.5,
      1,
    );
  }

  @override
  bool shouldRepaint(_StreakPainter old) =>
      old.accent != accent || old.neighbour != neighbour;
}
