import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Light in the accent (and a neighbouring hue) drawing rising bars with a
/// trend line, like progressive overload, beside the title at the top of a
/// screen and fading out downwards. Painted behind the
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
          painter: _ProgressPainter(accent, neighbour),
          size: Size.infinite,
        ),
      ),
    );
  }
}

/// A glowing stroke: a wide soft halo under a crisp line.
void _glowStroke(
  Canvas canvas,
  Path path,
  Color color, {
  double width = 2.5,
  double halo = 12,
  double haloAlpha = 0.35,
}) {
  canvas.drawPath(
    path,
    Paint()
      ..color = color.withValues(alpha: color.a * haloAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = halo
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, halo * 0.8),
  );
  canvas.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8),
  );
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.accent, this.neighbour);

  final Color accent;
  final Color neighbour;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const n = 7;
    final base = h * 0.5;
    final left = w * 0.46;
    final step = (w * 0.98 - left) / n;
    final barW = step * 0.42;
    final tops = <Offset>[];
    for (var i = 0; i < n; i++) {
      final t = i / (n - 1);
      final top = base - h * (0.1 + 0.36 * t);
      final x = left + step * i + (step - barW) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTRB(x, top, x + barW, base),
        topLeft: Radius.circular(barW / 2),
        topRight: Radius.circular(barW / 2),
      );
      final hue = Color.lerp(neighbour, accent, t)!;
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [hue.withValues(alpha: 0.45), hue.withValues(alpha: 0)],
          ).createShader(rect.outerRect),
      );
      _glowStroke(
        canvas,
        Path()
          ..moveTo(x + 2, top + 1)
          ..lineTo(x + barW - 2, top + 1),
        hue.withValues(alpha: 0.95),
        width: 2.5,
        halo: 10,
      );
      tops.add(Offset(x + barW / 2, top - h * 0.06));
    }
    // The trend line over the tops.
    final trend = Path()..moveTo(w * 0.3, base - h * 0.02);
    for (final p in tops) {
      trend.lineTo(p.dx, p.dy);
    }
    trend.lineTo(w * 1.05, tops.last.dy - h * 0.05);
    _glowStroke(
      canvas,
      trend,
      accent.withValues(alpha: 0.85),
      width: 2,
      halo: 12,
    );
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.accent != accent || old.neighbour != neighbour;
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
