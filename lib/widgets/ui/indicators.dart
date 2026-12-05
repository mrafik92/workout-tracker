import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Which meaning colour a [StatusBadge] carries. There is no neutral or
/// accent badge: plain facts are muted text, not pills.
enum BadgeTone { gold, success, danger }

/// A status that carries a meaning colour: "★ PR" (gold), "Done" (green),
/// "Missed" (red). Full radius, `wash(color)` fill, coloured 12 / 700 text.
/// At most one per card header or row. Weeks, counts and targets are never
/// badges.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.star = false,
  });

  /// A gold personal-record badge: "★ PR", or "★ 5" for a count of PRs.
  const StatusBadge.pr({super.key, this.label = 'PR'})
    : tone = BadgeTone.gold,
      star = true;

  final String label;
  final BadgeTone tone;

  /// Lead with a star (personal records).
  final bool star;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (tone) {
      BadgeTone.gold => c.gold,
      BadgeTone.success => c.success,
      BadgeTone.danger => c.danger,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.wash(color),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (star) ...[
            Icon(Icons.star_rounded, size: 14, color: color),
            const SizedBox(width: 3),
          ],
          Text(label, style: context.type.badge.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// A change against a previous value: "▲ 6.2%" in `success` or "▼ 3%" in
/// `danger`, 13 / 700, no container. Pass the magnitude without a sign; the
/// arrow says which way. [neutral] ("= 0 held") is muted.
///
/// The arrow always shows the direction; the colour says whether that is
/// good. By default up is good. Where lower is better (bodyweight on a
/// cut) pass `higherIsBetter: false` to [Delta.of], or [good] to the named
/// constructors; a null [good] draws the arrow in `textMuted` (a change
/// that is neither good nor bad, such as weight on a maintenance plan).
class Delta extends StatelessWidget {
  const Delta.up(this.label, {super.key, this.good = true})
    : direction = AxisDirection.up;
  const Delta.down(this.label, {super.key, this.good = false})
    : direction = AxisDirection.down;

  /// No change: muted, no arrow.
  const Delta.neutral(this.label, {super.key}) : direction = null, good = null;

  /// Picks the direction from [change] and formats its magnitude with
  /// [decimals] and [suffix]: `Delta.of(6.2, suffix: '%')` → "▲ 6.2%".
  /// [higherIsBetter] picks the colour: true (default) makes a rise green,
  /// false makes a fall green, null mutes both.
  factory Delta.of(
    num change, {
    String suffix = '',
    int decimals = 1,
    bool? higherIsBetter = true,
    Key? key,
  }) {
    final mag = change.abs();
    var s = mag.toStringAsFixed(decimals);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    final label = '$s$suffix';
    // A change that rounds to zero reads as no change.
    if (double.parse(s) == 0) return Delta.neutral(label, key: key);
    if (change > 0) {
      return Delta.up(label, key: key, good: higherIsBetter);
    }
    return Delta.down(
      label,
      key: key,
      good: higherIsBetter == null ? null : !higherIsBetter,
    );
  }

  final String label;
  final AxisDirection? direction;

  /// Whether this change is good (`success`), bad (`danger`) or neither
  /// (`textMuted`, null).
  final bool? good;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final arrow = switch (direction) {
      AxisDirection.up => '▲ ',
      AxisDirection.down => '▼ ',
      _ => '',
    };
    final color = direction == null || good == null
        ? c.textMuted
        : (good! ? c.success : c.danger);
    return Text(
      '$arrow$label',
      maxLines: 1,
      style: context.type.meta.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// A thin bar for how far along something is. Height 6, radius 3,
/// `surfaceHigh` track. Fill is `accent` for data (a goal, a phase) or
/// `success` for completion ([ProgressBar.complete]: tasks done, sets done).
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value}) : complete = false;

  const ProgressBar.complete({super.key, required this.value})
    : complete = true;

  /// 0–1; values outside are clamped.
  final double value;
  final bool complete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return Semantics(
      value: '${(v * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 6,
          width: double.infinity,
          child: ColoredBox(
            color: c.surfaceHigh,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: v),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: complete ? c.success : c.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a value sits against a target band ("your week vs healthy range"):
/// a [ProgressBar]-sized `surfaceHigh` track, the band from [low] to
/// [high] in `accentDim`, and a 12 dot at [value]. The dot is `accent`
/// unless [color] says the value is flagged (`gold` under, `danger` over).
/// [labels] are three `meta` words under the track: below, inside and above
/// the band ("Low", "Good", "High").
class RangeBar extends StatelessWidget {
  const RangeBar({
    super.key,
    required this.value,
    required this.low,
    required this.high,
    required this.max,
    this.color,
    this.labels,
  });

  final double value;

  /// Start and end of the target band, on the same scale as [value].
  final double low;
  final double high;

  /// The right end of the track.
  final double max;

  /// Dot colour; defaults to `accent`.
  final Color? color;

  /// Below, inside and above the band.
  final (String, String, String)? labels;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    double f(double v) => max <= 0 ? 0 : (v / max).clamp(0.0, 1.0);
    final lo = f(low);
    final hi = f(high).clamp(lo, 1.0);
    final at = f(value);
    const dot = 12.0;

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final dotLeft = (w * at - dot / 2).clamp(0.0, w - dot);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: dot,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: (dot - 6) / 2,
                    height: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.surfaceHigh,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Positioned(
                    left: w * lo,
                    width: w * (hi - lo),
                    top: (dot - 6) / 2,
                    height: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.accentDim,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Positioned(
                    left: dotLeft,
                    top: 0,
                    width: dot,
                    height: dot,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color ?? c.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (labels case (final a, final b, final z)) ...[
              const SizedBox(height: AppSpace.sm),
              SizedBox(
                height: 20,
                child: Stack(
                  children: [
                    Positioned(left: 0, child: Text(a, style: t.meta)),
                    Positioned(
                      left: w * lo,
                      width: w * (hi - lo),
                      child: Text(
                        b,
                        style: t.meta,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Positioned(right: 0, child: Text(z, style: t.meta)),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A labelled number: `meta` [label] over a `stat` [value] with its [unit]
/// in muted text ("Volume this week" / "18.4 t"). [small] uses `statSmall`
/// for secondary numbers. [caption] adds a `meta` line underneath
/// ("13 weight up · 0 reps up · 0 held"). [captionColor] colours that line
/// when it is a verdict ("Normal weight" in `success`): the number stays
/// neutral and only the verdict's text carries the meaning colour.
class StatBlock extends StatelessWidget {
  const StatBlock({
    super.key,
    this.label,
    required this.value,
    this.unit,
    this.caption,
    this.captionColor,
    this.small = false,
  });

  final String? label;
  final String value;
  final String? unit;
  final String? caption;

  /// A meaning colour for a verdict caption (`success`, `warning`,
  /// `danger`). Also bolds it so it reads as a verdict, not metadata.
  final Color? captionColor;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final numStyle = small ? t.statSmall : t.stat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: t.meta),
          const SizedBox(height: 2),
        ],
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: value, style: numStyle),
              if (unit != null) TextSpan(text: ' $unit', style: t.meta),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (caption != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            caption!,
            style: captionColor == null
                ? t.meta
                : t.meta.copyWith(
                    color: captionColor,
                    fontWeight: FontWeight.w600,
                  ),
          ),
        ],
      ],
    );
  }
}

/// The rest timer ring: 4 stroke, `accent` arc on a `surfaceHigh` track,
/// the time inside in `statSmall`. [progress] is the remaining fraction
/// (1 → full ring at the start of the rest).
///
/// [RingTimer.large] is the 144 ring with the label in `stat`, for a
/// full-screen countdown ("3, 2, 1" before a circuit) or the fasting hero
/// ("14:20" of a 16 h fast). [color] overrides the label colour (the
/// `success` "Go").
///
/// [complete] draws the arc in `success` instead of `accent`: a target
/// reached (a fast past its goal). [caption] adds one `meta` line under the
/// label inside the ring ("of 16 h").
class RingTimer extends StatelessWidget {
  const RingTimer({
    super.key,
    required this.progress,
    required this.label,
    this.size = 64,
    this.color,
    this.complete = false,
    this.caption,
  }) : large = false;

  const RingTimer.large({
    super.key,
    required this.progress,
    required this.label,
    this.size = 144,
    this.color,
    this.complete = false,
    this.caption,
  }) : large = true;

  final double progress;

  /// The time to show ("1:12").
  final String label;
  final double size;

  /// Label in `stat` instead of `statSmall`.
  final bool large;

  /// Label colour; defaults to `text`.
  final Color? color;

  /// The target is reached: the arc is `success`.
  final bool complete;

  /// One `meta` line under the label ("of 16 h").
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = large ? context.type.stat : context.type.statSmall;
    final style = color == null ? base : base.copyWith(color: color);
    final text = Text(label, style: style, maxLines: 1);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress.isNaN ? 0 : progress.clamp(0.0, 1.0),
          track: c.surfaceHigh,
          fill: complete ? c.success : c.accent,
        ),
        child: Center(
          child: caption == null
              ? text
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    Text(caption!, style: context.type.meta, maxLines: 1),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.track,
    required this.fill,
  });

  final double progress;
  final Color track;
  final Color fill;

  static const _stroke = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    canvas.drawArc(rect, 0, 6.283185307179586, false, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -1.5707963267948966,
        6.283185307179586 * progress,
        false,
        paint
          ..color = fill
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}

/// The last seven days as small dots over day letters, oldest first and
/// today last: a `success` dot for a day it was done, a `surfaceHigh` one
/// otherwise. Today's letter is in `text`, the rest in `axis`. Sits under
/// a row's subtitle (a flash workout's week).
class DayDots extends StatelessWidget {
  const DayDots({super.key, required this.days, this.today})
    : assert(days.length == 7);

  /// Seven flags, today last.
  final List<bool> days;

  /// Today's date, for the letters; now when null.
  final DateTime? today;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final now = today ?? DateTime.now();
    final done = days.where((d) => d).length;
    return Semantics(
      label: '$done of the last 7 days',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: days[i] ? c.success : c.surfaceHigh,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _letters[now.subtract(Duration(days: 6 - i)).weekday - 1],
                  style: i == 6 ? t.axis.copyWith(color: c.text) : t.axis,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
