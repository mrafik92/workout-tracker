import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';

/// The Set up stage (session spec §3 and §4 "Set up", design
/// `set-up.html`): the next exercise's figure, its name and plan, the
/// set-up countdown, the load for its first set, the newest note, an
/// optional RIR row for the set just logged, and −15, +15 and "I'm ready".
///
/// Built to sit inside a [StateFlood] with the white set-up flood
/// (`context.floods.setUp`): it holds no `GlobalKey`, never paints its own
/// background, and takes every colour from [SessionInk.of]. The host owns
/// the top bar, the timer and the safe area; this view fills the space it is
/// given. The figure and the countdown shrink on a short screen, the rest
/// keeps its size.
class SetUpView extends StatelessWidget {
  const SetUpView({
    super.key,
    this.figure,
    required this.name,
    required this.plan,
    required this.countdown,
    this.countdownSemantics,
    required this.load,
    this.loadLabel = 'Load for set 1',
    this.note,
    this.rirRow,
    required this.onAdjust,
    required this.onReady,
    this.readyLabel = "I'm ready",
  });

  /// The next exercise's motion figure, shown in a 168 px square tile.
  final Widget? figure;

  /// The exercise name ("Incline DB Bench Press").
  final String name;

  /// The plan line ("3 sets · 8–12 reps · target RIR 2").
  final String plan;

  /// The formatted countdown ("0:45"); the host ticks it.
  final String countdown;

  /// Read-out for the countdown ("45 seconds of set-up time left");
  /// defaults to "[countdown] of set-up time left".
  final String? countdownSemantics;

  /// The first set's load ("26 kg × 8", "12 reps", "0:45").
  final String load;

  /// The label over [load].
  final String loadLabel;

  /// The newest note for this exercise (seat, pin, bench angle), or null.
  final String? note;

  /// The RIR row for the set just logged, when Set up follows it directly
  /// (no rest). Filled by the host.
  final Widget? rirRow;

  /// −15 and +15: called with -15 or 15 seconds.
  final ValueChanged<int> onAdjust;

  /// "I'm ready": ends the stage now.
  final VoidCallback onReady;

  final String readyLabel;

  /// Design measures (set-up.html) that have no shared token.
  static const double figureSize = 168;
  static const double figureRadius = 28;
  static const double buttonHeight = 64;
  static const double sideMargin = 20;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final note = this.note;
    final rirRow = this.rirRow;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        sideMargin,
        AppSpace.sm,
        sideMargin,
        AppSpace.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The figure and the countdown share the free height in proportion
                // to their full sizes (168 px tile, 153 px of numeral line), so
                // both reach full size when there is room and shrink together
                // when there is not.
                Flexible(
                  flex: 168,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: figureSize,
                        maxHeight: figureSize,
                      ),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: ink.inset,
                            borderRadius: BorderRadius.circular(figureRadius),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(figureRadius),
                            child: figure ?? const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type.title.copyWith(
                    fontWeight: FontWeight.w800,
                    color: ink.text,
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  plan,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.body.copyWith(color: ink.muted),
                ),
                const SizedBox(height: AppSpace.md),
                Text(
                  'Set up',
                  textAlign: TextAlign.center,
                  style: type.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: ink.muted,
                  ),
                ),
                Flexible(
                  flex: 153,
                  child: Semantics(
                    liveRegion: true,
                    label:
                        countdownSemantics ?? '$countdown of set-up time left',
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        countdown,
                        maxLines: 1,
                        softWrap: false,
                        style: type.sessionSetUp.copyWith(color: ink.text),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            loadLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.meta.copyWith(color: ink.muted),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              load,
                              maxLines: 1,
                              softWrap: false,
                              style: type.sessionNext.copyWith(color: ink.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (note != null) ...[
                      const SizedBox(width: AppSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Your note',
                              maxLines: 1,
                              style: type.meta.copyWith(color: ink.muted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              note,
                              textAlign: TextAlign.right,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: type.body.copyWith(
                                fontWeight: FontWeight.w600,
                                color: ink.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                if (rirRow != null) ...[
                  const SizedBox(height: AppSpace.lg),
                  rirRow,
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            children: [
              _AdjustButton(
                label: '−15',
                semanticsLabel: '15 seconds less set-up time',
                onPressed: () => onAdjust(-15),
              ),
              const SizedBox(width: AppSpace.sm),
              _AdjustButton(
                label: '+15',
                semanticsLabel: '15 seconds more set-up time',
                onPressed: () => onAdjust(15),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: _ReadyButton(label: readyLabel, onPressed: onReady),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A 64 px square secondary button on the ink's inset (−15 and +15).
class _AdjustButton extends StatelessWidget {
  const _AdjustButton({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: SetUpView.buttonHeight,
        child: Material(
          color: ink.inset,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style: context.type.button.copyWith(color: ink.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadyButton extends StatelessWidget {
  const _ReadyButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: SetUpView.buttonHeight,
        child: Material(
          color: ink.primary,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(
              ink.onPrimary.withValues(alpha: 0.12),
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.headline.copyWith(
                  fontWeight: FontWeight.w800,
                  color: ink.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
