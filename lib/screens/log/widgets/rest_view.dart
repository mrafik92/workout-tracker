import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';

/// The Rest stage (session spec §4 "Rest", "Rest, new best" and "Rest before
/// the next exercise"; designs `rest.html`, `rest-new-best.html`,
/// `rest-next-exercise.html`).
///
/// From top to bottom: the logged line (or the new-best line), "Rest", the
/// countdown, "of 2:00", an optional [rir] row, the next block, and the
/// buttons −15, +15 and the primary one.
///
/// Built to sit inside a [StateFlood] under the session top bar: it never
/// paints a background, takes every colour from [SessionInk.of], holds no
/// `GlobalKey`, and lays out the same under either ink. Its only state is
/// the new-best swell's clock.
///
/// Motion (motion spec §5 "New best"): when [isNewBest] first shows, the
/// headline swells once to [newBestSwellScale] and back over
/// [AppMotion.settle], after [newBestSwellDelay] (the time the host's
/// flood takes to fill). The swell is a paint transform, so layout never
/// moves. Both copies under a [StateFlood] are created on the same frame
/// with the stage, so their clocks agree. Under reduced motion there is
/// no swell. It
/// fills the height it is given (put it in an `Expanded`). The host formats
/// every string and animates the countdown; this view only shows them.
///
/// When the height is tight (a 640 px phone) the countdown shrinks first,
/// the figure drops to [compactFigureSize], and [nextHistory] and
/// [nextAdvice] are left out, so nothing overflows.
class RestView extends StatelessWidget {
  const RestView({
    super.key,
    required this.logged,
    this.isNewBest = false,
    this.newBestSwellDelay = Duration.zero,
    this.beats,
    this.onEditLogged,
    this.stageLabel = 'Rest',
    required this.countdown,
    this.countdownSemantics,
    this.total,
    this.rir,
    this.nextLabel = 'Next',
    this.setUpHint,
    required this.nextValue,
    this.nextExercise,
    this.nextDetail,
    this.nextFigure,
    this.nextHistory,
    this.nextAdvice,
    this.adjustSeconds = 15,
    required this.onAdjust,
    required this.primaryLabel,
    required this.onPrimary,
  });

  /// The set just logged: "Set 2 logged · 82.5 kg × 7", "Bench Press done ·
  /// 82.5 kg × 8, 7, 8", or on a new best "New best · 82.5 kg × 8".
  final String logged;

  /// Shows [logged] as a new best: a star and the bolder title. The host
  /// also picks `FloodColors.best` for the flood.
  final bool isNewBest;

  /// How long after the new best first shows the headline swells: the
  /// time the flood takes to fill, so it swells "when the yellow flood is
  /// full". Zero (the default) swells at once, for a flood that starts full.
  final Duration newBestSwellDelay;

  /// The new-best headline's largest scale.
  static const double newBestSwellScale = 1.06;

  /// Under a new best: "Beats 80 kg × 8 from 20 Nov". Ignored otherwise.
  final String? beats;

  /// The "Edit" action on the logged line; hidden when null.
  final VoidCallback? onEditLogged;

  /// The label over the countdown.
  final String stageLabel;

  /// The countdown text ("1:12"), already formatted by the host.
  final String countdown;

  /// Screen reader text for the countdown ("1 minute 12 seconds of rest
  /// left"); defaults to [countdown].
  final String? countdownSemantics;

  /// Under the countdown: "of 2:00". Hidden when null.
  final String? total;

  /// The RIR row ([RirRow]) for the set just logged, or null when it is not
  /// asked (timed sets).
  final Widget? rir;

  /// "Next · set 3 of 3", or "Next up" before a different exercise.
  final String nextLabel;

  /// "1:00 to set up after this rest", joined to [nextLabel] with " · ".
  final String? setUpHint;

  /// The next set's load: "82.5 kg × 8".
  final String nextValue;

  /// The next exercise's name when it differs from this one. With it the
  /// next block shows the figure tile, the name, [nextDetail] and a smaller
  /// [nextValue]; without it, the label and a big [nextValue].
  final String? nextExercise;

  /// "3 sets · 8–12 reps · target RIR 2", under [nextExercise].
  final String? nextDetail;

  /// The next exercise's motion figure, drawn in a [figureSize] tile. Only
  /// used with [nextExercise].
  final Widget? nextFigure;

  /// "Last time 24 kg × 12, 11, 10", under the next exercise.
  final String? nextHistory;

  /// The suggestion's message, in the accent colour on the ground.
  final String? nextAdvice;

  /// The step of the −/+ buttons, in seconds.
  final int adjustSeconds;

  /// −[adjustSeconds] or +[adjustSeconds] was pressed.
  final ValueChanged<int>? onAdjust;

  /// "Start set 3", or "Skip to set-up" before a different exercise.
  final String primaryLabel;
  final VoidCallback? onPrimary;

  /// The figure tile beside the next exercise.
  static const double figureSize = 96;
  static const double compactFigureSize = 64;

  /// Below this height for the part between the logged line and the
  /// buttons, the view goes compact.
  static const double compactBelow = 420;

  static const double _loggedHeight = 44;
  static const double _buttonSize = 64;

  /// The next exercise's load beside its figure (`rest-next-exercise.html`,
  /// 32 px). The type scale has no token this size yet; derived from
  /// [AppTypography.sessionNext] until one lands.
  static const double _nextValueScale = 32 / 44;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LoggedLine(
          logged: logged,
          isNewBest: isNewBest,
          swellDelay: newBestSwellDelay,
          beats: isNewBest ? beats : null,
          onEdit: onEditLogged,
        ),
        const SizedBox(height: AppSpace.lg),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) =>
                _middle(context, compact: constraints.maxHeight < compactBelow),
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        _Buttons(
          adjustSeconds: adjustSeconds,
          onAdjust: onAdjust,
          primaryLabel: primaryLabel,
          onPrimary: onPrimary,
        ),
      ],
    );
  }

  Widget _middle(BuildContext context, {required bool compact}) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final gap = compact ? AppSpace.md : AppSpace.xl;
    final rir = this.rir;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          stageLabel,
          textAlign: TextAlign.center,
          maxLines: 1,
          style: type.body.copyWith(
            fontWeight: FontWeight.w600,
            color: ink.muted,
          ),
        ),
        Flexible(
          child: Semantics(
            label: countdownSemantics ?? countdown,
            liveRegion: true,
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                countdown,
                maxLines: 1,
                softWrap: false,
                style: type.sessionTimer.copyWith(color: ink.text),
              ),
            ),
          ),
        ),
        if (total != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            total!,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: type.body.copyWith(color: ink.muted),
          ),
        ],
        if (rir != null) ...[SizedBox(height: gap), rir],
        SizedBox(height: gap),
        if (nextExercise == null)
          _nextSimple(context)
        else
          _nextExercise(context, compact: compact),
      ],
    );
  }

  String get _nextLabelLine =>
      setUpHint == null ? nextLabel : '$nextLabel · $setUpHint';

  Widget _nextSimple(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _nextLabelLine,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type.meta.copyWith(color: ink.muted),
        ),
        const SizedBox(height: 2),
        _OneLine(nextValue, style: type.sessionNext.copyWith(color: ink.text)),
      ],
    );
  }

  Widget _nextExercise(BuildContext context, {required bool compact}) {
    final ink = SessionInk.of(context);
    final colors = context.colors;
    final type = context.type;
    final tile = compact ? compactFigureSize : figureSize;
    final valueStyle = type.sessionNext.copyWith(
      color: ink.text,
      fontSize: type.sessionNext.fontSize! * _nextValueScale,
      height: 1.05,
    );
    final showHistory = !compact && nextHistory != null;
    final showAdvice = !compact && nextAdvice != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _nextLabelLine,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type.meta.copyWith(color: ink.muted),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (nextFigure != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: ColoredBox(
                  color: ink.inset,
                  child: SizedBox.square(dimension: tile, child: nextFigure),
                ),
              ),
              const SizedBox(width: AppSpace.lg),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    nextExercise!,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: type.title.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      height: 1.15,
                      color: ink.text,
                    ),
                  ),
                  if (nextDetail != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      nextDetail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.meta.copyWith(color: ink.muted),
                    ),
                  ],
                  const SizedBox(height: AppSpace.xs),
                  _OneLine(nextValue, style: valueStyle),
                ],
              ),
            ),
          ],
        ),
        if (showHistory || showAdvice) const SizedBox(height: AppSpace.md),
        if (showHistory)
          Text(
            nextHistory!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type.body.copyWith(color: ink.muted),
          ),
        if (showHistory && showAdvice) const SizedBox(height: AppSpace.xs),
        if (showAdvice)
          Text(
            nextAdvice!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // The accent reads on iron only; on a flood it takes the ink.
            style: type.body.copyWith(
              fontWeight: FontWeight.w600,
              color: ink.onFlood ? ink.text : colors.accent,
            ),
          ),
      ],
    );
  }
}

/// A numeral line that scales down instead of wrapping or overflowing.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, maxLines: 1, softWrap: false, style: style),
  );
}

/// The logged set with a check and "Edit", or the new best with a star.
class _LoggedLine extends StatelessWidget {
  const _LoggedLine({
    required this.logged,
    required this.isNewBest,
    required this.swellDelay,
    required this.beats,
    required this.onEdit,
  });

  final String logged;
  final bool isNewBest;
  final Duration swellDelay;
  final String? beats;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final colors = context.colors;
    final type = context.type;
    // Meaning colours (green check, gold star, blue link) read on iron only;
    // on a flood everything takes the ink.
    final Color iconColor;
    if (ink.onFlood) {
      iconColor = ink.text;
    } else {
      iconColor = isNewBest ? colors.gold : colors.success;
    }
    final beats = this.beats;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: RestView._loggedHeight),
      child: Row(
        children: [
          Icon(
            isNewBest ? Icons.star_rounded : Icons.check_rounded,
            size: isNewBest ? 24 : 20,
            color: iconColor,
          ),
          SizedBox(width: isNewBest ? 10 : AppSpace.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Swell(
                  active: isNewBest,
                  delay: swellDelay,
                  child: Text(
                    logged,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: isNewBest
                        ? type.headline.copyWith(
                            fontWeight: FontWeight.w800,
                            color: ink.text,
                          )
                        : type.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: ink.text,
                          ),
                  ),
                ),
                if (beats != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    beats,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.meta.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onEdit != null)
            Semantics(
              button: true,
              label: 'Edit the logged set',
              onTap: onEdit,
              excludeSemantics: true,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onEdit,
                  overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: RestView._loggedHeight,
                      minWidth: RestView._loggedHeight,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.xs,
                        ),
                        child: Text(
                          'Edit',
                          style: ink.onFlood
                              ? type.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: ink.text,
                                  decoration: TextDecoration.underline,
                                  decorationColor: ink.text,
                                )
                              : type.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colors.accent,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Swells [child] once to [RestView.newBestSwellScale] and back when
/// [active] first turns true (on the first frame, or later), after
/// [delay]. One clock per copy, started on the frame [active] turns true,
/// so the two copies under a flood show the same scale.
class _Swell extends StatefulWidget {
  const _Swell({
    required this.active,
    required this.delay,
    required this.child,
  });

  final bool active;
  final Duration delay;
  final Widget child;

  @override
  State<_Swell> createState() => _SwellState();
}

class _SwellState extends State<_Swell> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this);
  bool _started = false;

  /// Up to the peak and back, both arriving with weight.
  static final Animatable<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: RestView.newBestSwellScale,
      ).chain(CurveTween(curve: AppMotion.weight)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: RestView.newBestSwellScale,
        end: 1.0,
      ).chain(CurveTween(curve: AppMotion.weight)),
      weight: 1,
    ),
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.active) _start();
  }

  @override
  void didUpdateWidget(_Swell old) {
    super.didUpdateWidget(old);
    if (!old.active && widget.active) {
      _start();
    } else if (!widget.active) {
      _clock.value = 0;
    }
  }

  void _start() {
    _started = true;
    if (AppMotion.reduced(context)) {
      _clock.value = 0;
      return;
    }
    _clock
      ..duration = widget.delay + AppMotion.settle
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// The scale at clock value [t]: 1 during the delay and at rest.
  double _scaleAt(double t) {
    final total = _clock.duration?.inMicroseconds ?? 0;
    if (total == 0 || !_clock.isAnimating) return 1;
    final begin = widget.delay.inMicroseconds / total;
    if (t <= begin) return 1;
    return _scale.transform(((t - begin) / (1 - begin)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _clock,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: _scaleAt(_clock.value),
        alignment: AlignmentDirectional.centerStart.resolve(
          Directionality.of(context),
        ),
        child: child,
      ),
    );
  }
}

/// −15, +15 and the primary button, 64 px high.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.adjustSeconds,
    required this.onAdjust,
    required this.primaryLabel,
    required this.onPrimary,
  });

  final int adjustSeconds;
  final ValueChanged<int>? onAdjust;
  final String primaryLabel;
  final VoidCallback? onPrimary;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final onAdjust = this.onAdjust;
    return SizedBox(
      height: RestView._buttonSize,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SessionButton(
            width: RestView._buttonSize,
            fill: ink.inset,
            label: '−$adjustSeconds',
            semanticsLabel: '$adjustSeconds seconds less rest',
            style: type.button.copyWith(color: ink.text),
            onPressed: onAdjust == null ? null : () => onAdjust(-adjustSeconds),
          ),
          const SizedBox(width: AppSpace.sm),
          _SessionButton(
            width: RestView._buttonSize,
            fill: ink.inset,
            label: '+$adjustSeconds',
            semanticsLabel: '$adjustSeconds seconds more rest',
            style: type.button.copyWith(color: ink.text),
            onPressed: onAdjust == null ? null : () => onAdjust(adjustSeconds),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: _SessionButton(
              fill: ink.primary,
              label: primaryLabel,
              style: type.headline.copyWith(
                fontWeight: FontWeight.w800,
                color: ink.onPrimary,
              ),
              onPressed: onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionButton extends StatelessWidget {
  const _SessionButton({
    this.width,
    required this.fill,
    required this.label,
    this.semanticsLabel,
    required this.style,
    required this.onPressed,
  });

  final double? width;
  final Color fill;
  final String label;
  final String? semanticsLabel;
  final TextStyle style;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel ?? label,
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: style,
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
