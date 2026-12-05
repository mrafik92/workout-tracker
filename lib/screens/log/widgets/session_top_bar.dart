import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';

/// The few colours a session view needs beyond [SessionInk]: the raised
/// tone (figure tile, current chip, progress track), the accent (advice
/// line) and success (a logged set's tick).
///
/// On the iron ground they are the session theme's `surfaceHigh`, `accent`
/// and `success`. Inside a flood they fall back to the flood's own ink
/// (inset, text, text), so nothing off-palette ever sits on a plate colour.
extension SessionInkTones on SessionInk {
  /// Figure tile, current chip, progress-segment track.
  Color raised(BuildContext context) =>
      onFlood ? inset : context.colors.surfaceHigh;

  /// The advice line.
  Color accent(BuildContext context) => onFlood ? text : context.colors.accent;

  /// The tick on a logged set.
  Color success(BuildContext context) =>
      onFlood ? text : context.colors.success;
}

/// The bar at the top of every session stage (session spec §4 "Top bar"):
/// one progress segment per plan item, then the plan button, the workout
/// name and the elapsed time.
///
/// Presentational: the host formats [title] ("Push day A · exercise 2 of
/// 5") and [elapsed] ("27:20") and computes [segments]. It applies no outer
/// padding; the host places it inside the stage's margins. Colours come
/// from [SessionInk.of], so it reads on the ground and inside a
/// [StateFlood].
///
/// Motion (motion spec §5 "A set is logged"): when a segment's value
/// changes it slides to its new fill over [AppMotion.rise] with
/// [AppMotion.weight]; the first build shows the values as given, and
/// under reduced motion every change is a cut. Each copy under a
/// [StateFlood] animates from the value it last showed, so two copies
/// built together stay on the same frame. A flood copy created by the
/// change itself (the flood arriving with the rest) starts at the new
/// fill: a flood rising over the same [AppMotion.rise] reaches the bar
/// only as the fill ends, so the two copies meet at the same fill.
class SessionTopBar extends StatelessWidget {
  const SessionTopBar({
    super.key,
    required this.segments,
    required this.title,
    required this.elapsed,
    required this.onOpenPlan,
    this.segmentsSemantics,
  });

  /// One entry per plan item: how much of it is logged, 0 to 1 (clamped).
  final List<double> segments;

  /// Workout name and position, in muted text.
  final String title;

  /// Elapsed time, already formatted.
  final String elapsed;

  /// Opens the plan sheet.
  final VoidCallback? onOpenPlan;

  /// Read-out for the segments ("Exercise 2 of 5"); none when null.
  final String? segmentsSemantics;

  /// Height of a progress segment.
  static const double segmentHeight = 4;

  /// The plan button's diameter.
  static const double planButtonSize = 44;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final track = ink.raised(context);
    final fill = AppMotion.of(context, AppMotion.rise);

    Widget bar = Row(
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpace.xs),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(segmentHeight / 2),
              child: SizedBox(
                height: segmentHeight,
                child: ColoredBox(
                  color: track,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: segments[i].clamp(0.0, 1.0)),
                    duration: fill,
                    curve: AppMotion.weight,
                    builder: (context, value, child) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: value,
                      child: child,
                    ),
                    child: ColoredBox(color: ink.text),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    bar = segmentsSemantics == null
        ? ExcludeSemantics(child: bar)
        : Semantics(
            label: segmentsSemantics,
            excludeSemantics: true,
            child: bar,
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        const SizedBox(height: AppSpace.md),
        SizedBox(
          height: planButtonSize,
          child: Row(
            children: [
              Semantics(
                button: true,
                enabled: onOpenPlan != null,
                label: 'Open the workout plan',
                excludeSemantics: true,
                child: SizedBox.square(
                  dimension: planButtonSize,
                  child: Material(
                    color: ink.inset,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onOpenPlan,
                      overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
                      child: Icon(
                        Icons.notes_rounded,
                        size: 20,
                        color: ink.text,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.meta.copyWith(color: ink.muted),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Text(
                elapsed,
                maxLines: 1,
                style: type.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: ink.text,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
