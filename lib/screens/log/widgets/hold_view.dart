import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';

/// The Hold stage of a timed set (session spec §3 and §4 "Hold", design
/// `hold.html`): the figure, the exercise name and set line, the elapsed
/// time at 190 px, "Target 0:45 · best 0:52", an optional row of set chips,
/// and a 116 px Stop button. **The whole surface is the Stop button**: a tap
/// anywhere calls [onStop].
///
/// Built to sit inside a [StateFlood] with the green hold flood
/// (`context.floods.hold`), whose level rises towards the target: it holds
/// no `GlobalKey`, never paints its own background, and takes every colour
/// from [SessionInk.of]. Both copies carry the same [onStop], so a tap lands
/// whichever copy is on top. The host owns the top bar, the clock and the
/// safe area; the elapsed numeral shrinks on a short screen.
class HoldView extends StatelessWidget {
  const HoldView({
    super.key,
    this.figure,
    required this.name,
    required this.subtitle,
    required this.elapsed,
    this.elapsedSemantics,
    required this.targetLine,
    this.sets,
    required this.onStop,
    this.stopLabel = 'Stop',
    this.stopHint = 'or tap anywhere on the screen',
  });

  /// The exercise's motion figure, shown in a 96 px square tile.
  final Widget? figure;

  /// The exercise name ("Plank").
  final String name;

  /// The set line ("Set 2 of 3 · hold").
  final String subtitle;

  /// The formatted elapsed time ("0:27"); the host ticks it.
  final String elapsed;

  /// Read-out for the elapsed time ("27 seconds held"); defaults to
  /// "[elapsed] held".
  final String? elapsedSemantics;

  /// The target and best line ("Target 0:45 · best 0:52").
  final String targetLine;

  /// Optional set chips under the target line (the host can pass the same
  /// chips Lift shows).
  final Widget? sets;

  /// Stop: ends the hold and logs the elapsed time.
  final VoidCallback onStop;

  final String stopLabel;
  final String stopHint;

  /// Design measures (hold.html) that have no shared token.
  static const double figureSize = 96;
  static const double stopHeight = 116;
  static const double stopRadius = 28;
  static const double sideMargin = 20;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final sets = this.sets;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onStop,
      excludeFromSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          sideMargin,
          AppSpace.lg,
          sideMargin,
          AppSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: figureSize,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink.inset,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: figure ?? const SizedBox.expand(),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: type.title.copyWith(
                          fontWeight: FontWeight.w800,
                          color: ink.text,
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.body.copyWith(color: ink.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpace.lg),
                  Text(
                    'Holding',
                    textAlign: TextAlign.center,
                    style: type.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink.muted,
                    ),
                  ),
                  Flexible(
                    child: Semantics(
                      label: elapsedSemantics ?? '$elapsed held',
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          elapsed,
                          maxLines: 1,
                          softWrap: false,
                          style: type.sessionTimer.copyWith(color: ink.text),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    targetLine,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.body.copyWith(color: ink.muted),
                  ),
                  if (sets != null) ...[
                    const SizedBox(height: AppSpace.xl),
                    sets,
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            _StopButton(label: stopLabel, hint: stopHint, onPressed: onStop),
          ],
        ),
      ),
    );
  }
}

class _StopButton extends StatelessWidget {
  const _StopButton({
    required this.label,
    required this.hint,
    required this.onPressed,
  });

  final String label;
  final String hint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      excludeSemantics: true,
      child: SizedBox(
        height: HoldView.stopHeight,
        child: Material(
          color: ink.primary,
          borderRadius: BorderRadius.circular(HoldView.stopRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(
              ink.onPrimary.withValues(alpha: 0.12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: type.display.copyWith(color: ink.onPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: ink.onPrimaryMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
