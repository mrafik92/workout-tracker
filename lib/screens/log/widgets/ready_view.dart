import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';
import '../active_session_controller.dart' show ReadyMarkerTone;
import 'lift_view.dart';
import 'plan_sheet.dart';
import 'session_top_bar.dart';

// ─── View model ─────────────────────────────────────────────────────────────
//
// The Ready view does not read the session controller. The screen maps its
// items to [ReadyItem]s (one per plan item, in order) and formats every
// string; the controller's `readyFocusLine`, `markerFor`, `readySummary`,
// `readyFirstLine`, `resumeLine` and `estimateMinutes` give most of them.

/// Where a Ready row stands. A new workout has only [toDo] rows.
enum ReadyRowState {
  /// Not started.
  toDo,

  /// Every set logged: muted, with a check.
  done,

  /// The set Resume returns to is in this row: "Next" on the right.
  next,
}

/// How a row's figure moves (spec §5 "Ready arrives"). Hand it to the
/// figure, e.g. `ExerciseMedia(…, animate: m.animate, plays: m.plays)`.
@immutable
class ReadyFigureMotion {
  const ReadyFigureMotion._(this.animate, this.plays);

  /// Before the row has landed: the still pose.
  static const still = ReadyFigureMotion._(false, null);

  /// A row that has landed: one rep, then the still pose.
  static const once = ReadyFigureMotion._(true, 1);

  /// The lead row (the first exercise, or the next one when resuming): it
  /// keeps moving once it has landed.
  static const loop = ReadyFigureMotion._(true, null);

  final bool animate;

  /// Reps before holding the still; null loops.
  final int? plays;

  @override
  String toString() => 'ReadyFigureMotion($animate, $plays)';
}

/// Builds a row's figure for the motion the view asks for. Called again
/// when the row lands, so return the same widget type each time (its state
/// carries over and the rep starts then).
typedef ReadyFigureBuilder =
    Widget Function(BuildContext context, ReadyFigureMotion motion);

/// One exercise row: a standalone exercise or one exercise of a circuit.
@immutable
class ReadyExercise {
  const ReadyExercise({
    required this.name,
    required this.summary,
    this.figure,
    this.marker,
    this.markerTone = ReadyMarkerTone.muted,
    this.state = ReadyRowState.toDo,
  });

  final String name;

  /// "3 × 8–12 · 82.5 kg"; on a done row what was logged, "50 kg × 8, 8, 7".
  final String summary;

  /// The figure in the 44 px tile; an empty tile when null.
  final ReadyFigureBuilder? figure;

  /// What today asks for ("+2.5 kg", "Same", "New"). Shown on [ReadyRowState.toDo]
  /// rows only; none when null.
  final String? marker;
  final ReadyMarkerTone markerTone;

  final ReadyRowState state;
}

/// One plan item: an exercise, or a circuit with its exercises.
@immutable
class ReadyItem {
  /// A standalone exercise.
  const ReadyItem.exercise(ReadyExercise this.exercise)
    : circuitName = null,
      circuitSummary = null,
      circuitState = ReadyRowState.toDo,
      circuitExercises = const [];

  /// A circuit: [name] ("Arm circuit"), [summary] ("3 rounds · 2
  /// exercises"), and its exercises in order.
  const ReadyItem.circuit({
    required String name,
    required String summary,
    required List<ReadyExercise> exercises,
    ReadyRowState state = ReadyRowState.toDo,
  }) : exercise = null,
       circuitName = name,
       circuitSummary = summary,
       circuitState = state,
       circuitExercises = exercises;

  /// Set for a standalone exercise, null for a circuit.
  final ReadyExercise? exercise;
  final String? circuitName;
  final String? circuitSummary;
  final ReadyRowState circuitState;
  final List<ReadyExercise> circuitExercises;

  bool get isCircuit => exercise == null;
}

/// One numeral with its label: "Exercises 5", "Minutes, about 50",
/// "Time so far 21:40".
@immutable
class ReadyStat {
  const ReadyStat({required this.label, required this.value});

  final String label;

  /// Formatted; empty leaves the numeral blank (no start time saved).
  final String value;
}

// ─── View ───────────────────────────────────────────────────────────────────

/// The Ready stage (spec `2026-12-05-session-ready-and-motion.md` §3,
/// designs `ready.html` and `ready-resume.html`): the workout before its
/// first set, or a paused one before it resumes.
///
/// Top to bottom: close and "Edit plan", the [context] line, the [title],
/// three [stats], the optional [focus] line in the accent colour, one row
/// per exercise (scrolling when long), and the primary button with
/// [primaryLabel] ("Start", "Resume") and [primarySubLabel] under it. With
/// [onStartOver] or [onDiscard] it is the resume form: shorter rows, and
/// "Start over" and "Discard workout" under the button.
///
/// Presentational: data in, callbacks out. It paints no background and
/// applies no outer padding. Place it exactly like [LiftView] (inside the
/// `SafeArea`, the 20 px stage margins and [AppSpace.lg] at the bottom) and
/// its button has Done's size and place. Colours come from [SessionInk.of]
/// and the session theme; it holds no `GlobalKey`, so it can sit under a
/// `StateFlood`.
///
/// **Arrival:** title and numerals are there at once; rows fade and rise
/// [arrivalRise] px, [AppMotion.stagger] apart (at most
/// [maxStaggered] staggered, the rest land with the last of those). As a
/// row lands its figure is rebuilt with [ReadyFigureMotion.once], and the
/// lead row's with [ReadyFigureMotion.loop]. The button works from the first
/// frame. Under reduced motion every row is there at once, already landed.
/// Rows added later (after "Edit plan") appear without arriving.
class ReadyView extends StatefulWidget {
  const ReadyView({
    super.key,
    required this.context,
    required this.title,
    required this.stats,
    this.focus,
    required this.items,
    this.primaryLabel = 'Start',
    required this.primarySubLabel,
    required this.onClose,
    this.onEditPlan,
    required this.onPrimary,
    this.onStartOver,
    this.onDiscard,
  });

  /// "Hypertrophy · week 3 of 8", "Flash workout", "Paused 25 min ago".
  final String context;

  /// The workout's name.
  final String title;

  /// Exercises, sets and minutes; or sets done, sets left and time so far.
  final List<ReadyStat> stats;

  /// "Add weight on 2 of 5 lifts today"; none when null.
  final String? focus;

  final List<ReadyItem> items;

  /// "Start" or "Resume".
  final String primaryLabel;

  /// "First: Overhead Press · 50 kg × 8", "Incline DB Bench Press · set 1
  /// of 3".
  final String primarySubLabel;

  /// Leave without starting (or keep the paused workout).
  final VoidCallback onClose;

  /// "Edit plan"; hidden when null.
  final VoidCallback? onEditPlan;

  /// Start or Resume.
  final VoidCallback? onPrimary;

  /// "Start over" (resume form).
  final VoidCallback? onStartOver;

  /// "Discard workout" (resume form).
  final VoidCallback? onDiscard;

  /// The figure tile's side.
  static const double thumbSize = 44;

  /// Row heights of the two forms (designs).
  static const double rowHeight = 60;
  static const double resumeRowHeight = 56;

  /// How far a row rises as it arrives.
  static const double arrivalRise = 12;

  /// Rows past this many land together with the last staggered one.
  static const int maxStaggered = 8;

  /// Below this height the button takes Lift's compact size: the height at
  /// which Lift goes compact, plus the top bar Ready does not have.
  static const double compactBelow =
      LiftView.compactBelow +
      SessionTopBar.segmentHeight +
      AppSpace.md +
      SessionTopBar.planButtonSize +
      AppSpace.lg;

  /// The time until the last staggered of [rows] rows has landed.
  static Duration arrivalDuration(int rows) {
    final staggered = math.min(math.max(rows, 1), maxStaggered);
    return AppMotion.stagger * (staggered - 1) + AppMotion.settle;
  }

  bool get _resume => onStartOver != null || onDiscard != null;

  @override
  State<ReadyView> createState() => _ReadyViewState();
}

class _ReadyViewState extends State<ReadyView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _arrival = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      // Reduced motion switched on mid-arrival: cut to the end.
      if (AppMotion.reduced(context) && _arrival.isAnimating) {
        _arrival.value = 1;
      }
      return;
    }
    _started = true;
    final rows = _rowCount(widget.items);
    _arrival.duration = ReadyView.arrivalDuration(rows);
    if (AppMotion.reduced(context) || rows == 0) {
      _arrival.value = 1;
    } else {
      _arrival.forward();
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  static int _rowCount(List<ReadyItem> items) => items.fold(
    0,
    (n, i) => n + (i.isCircuit ? 1 + i.circuitExercises.length : 1),
  );

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final w = widget;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < ReadyView.compactBelow;
        final gap = compact ? AppSpace.md : AppSpace.lg + AppSpace.xs;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopRow(
              resume: w._resume,
              onClose: w.onClose,
              onEditPlan: w.onEditPlan,
            ),
            SizedBox(height: gap),
            Text(
              w.context,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.meta.copyWith(color: ink.muted),
            ),
            const SizedBox(height: AppSpace.xs),
            Semantics(
              header: true,
              child: Text(
                w.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: type.largeTitle.copyWith(color: ink.text),
              ),
            ),
            SizedBox(height: gap),
            _Stats(stats: w.stats),
            if (w.focus != null) ...[
              const SizedBox(height: AppSpace.md),
              Text(
                w.focus!,
                style: type.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: ink.accent(context),
                ),
              ),
            ],
            SizedBox(height: gap),
            Expanded(child: _rows(context)),
            const SizedBox(height: AppSpace.lg),
            _PrimaryButton(
              label: w.primaryLabel,
              subLabel: w.primarySubLabel,
              height: compact
                  ? LiftView.compactDoneHeight
                  : LiftView.doneHeight,
              onPressed: w.onPrimary,
            ),
            if (w._resume) ...[
              const SizedBox(height: AppSpace.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (w.onStartOver != null)
                    Flexible(
                      child: _LinkButton(
                        label: 'Start over',
                        color: ink.accent(context),
                        onTap: w.onStartOver!,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (w.onDiscard != null) ...[
                    const SizedBox(width: AppSpace.md),
                    Flexible(
                      child: _LinkButton(
                        label: 'Discard workout',
                        color: ink.onFlood ? ink.text : context.colors.danger,
                        onTap: w.onDiscard!,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _rows(BuildContext context) {
    final w = widget;
    final height = w._resume ? ReadyView.resumeRowHeight : ReadyView.rowHeight;

    // The lead figure keeps moving: the next exercise when resuming, else
    // the first exercise still to do.
    final exercises = [
      for (final item in w.items)
        if (item.isCircuit) ...item.circuitExercises else item.exercise!,
    ];
    var lead = exercises.indexWhere((e) => e.state == ReadyRowState.next);
    if (lead < 0) {
      lead = exercises.indexWhere((e) => e.state == ReadyRowState.toDo);
    }
    var n = 0; // position in [exercises]

    final rows = <Widget Function(bool landed)>[];
    for (final item in w.items) {
      if (!item.isCircuit) {
        final e = item.exercise!;
        final isLead = n++ == lead;
        rows.add((landed) => _exerciseRow(e, landed, isLead, height));
        continue;
      }
      rows.add(
        (_) => PlanRow(
          name: item.circuitName!,
          summary: item.circuitSummary!,
          thumbnail: const Icon(Icons.repeat_rounded),
          state: _planState(item.circuitState),
          height: height,
          thumbnailSize: ReadyView.thumbSize,
          padding: EdgeInsets.zero,
          divider: true,
          trailing: item.circuitState == ReadyRowState.next
              ? const _NextLabel()
              : null,
        ),
      );
      for (final e in item.circuitExercises) {
        final isLead = n++ == lead;
        rows.add(
          (landed) => Padding(
            padding: const EdgeInsets.only(left: AppSpace.xl),
            child: _exerciseRow(
              e,
              landed,
              isLead,
              PlanRow.compactRowHeight,
              compact: true,
            ),
          ),
        );
      }
    }

    final total = _arrival.duration ?? ReadyView.arrivalDuration(rows.length);
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final slot = math.min(i, ReadyView.maxStaggered - 1);
        final start =
            (AppMotion.stagger * slot).inMicroseconds / total.inMicroseconds;
        final end =
            (AppMotion.stagger * slot + AppMotion.settle).inMicroseconds /
            total.inMicroseconds;
        final curve = Interval(
          start.clamp(0.0, 1.0),
          end.clamp(0.0, 1.0),
          curve: AppMotion.weight,
        );
        return AnimatedBuilder(
          animation: _arrival,
          builder: (context, _) {
            final v = _arrival.value;
            final t = v >= 1 ? 1.0 : curve.transform(v);
            // The same tree before and after landing, so the figure keeps
            // its state and starts its rep when it lands.
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * ReadyView.arrivalRise),
                child: rows[i](t >= 1),
              ),
            );
          },
        );
      },
    );
  }

  Widget _exerciseRow(
    ReadyExercise e,
    bool landed,
    bool lead,
    double height, {
    bool compact = false,
  }) {
    final motion = !landed
        ? ReadyFigureMotion.still
        : lead
        ? ReadyFigureMotion.loop
        : ReadyFigureMotion.once;
    final Widget? trailing = switch (e.state) {
      ReadyRowState.next => const _NextLabel(),
      ReadyRowState.toDo when e.marker != null => _Marker(
        text: e.marker!,
        tone: e.markerTone,
      ),
      _ => null,
    };
    return PlanRow(
      name: e.name,
      summary: e.summary,
      thumbnail: e.figure == null
          ? null
          : Builder(builder: (context) => e.figure!(context, motion)),
      state: _planState(e.state),
      compact: compact,
      height: height,
      thumbnailSize: compact ? null : ReadyView.thumbSize,
      padding: EdgeInsets.zero,
      divider: !compact,
      trailing: trailing,
    );
  }

  static PlanItemState _planState(ReadyRowState s) => switch (s) {
    ReadyRowState.done => PlanItemState.done,
    _ => PlanItemState.todo,
  };
}

// ─── Parts ──────────────────────────────────────────────────────────────────

/// Close on the left, "Edit plan" on the right.
class _TopRow extends StatelessWidget {
  const _TopRow({
    required this.resume,
    required this.onClose,
    required this.onEditPlan,
  });

  final bool resume;
  final VoidCallback onClose;
  final VoidCallback? onEditPlan;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return SizedBox(
      height: _size,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            button: true,
            label: resume
                ? 'Close and keep the workout paused'
                : 'Close without starting',
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: _size,
              child: Material(
                color: ink.inset,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onClose,
                  overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
                  child: Icon(Icons.close_rounded, size: 20, color: ink.text),
                ),
              ),
            ),
          ),
          if (onEditPlan != null)
            _LinkButton(
              label: 'Edit plan',
              color: ink.accent(context),
              onTap: onEditPlan!,
            ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.stats});

  final List<ReadyStat> stats;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stats[i].label,
                  maxLines: 2,
                  style: type.meta.copyWith(color: ink.muted),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    // A blank numeral keeps its line.
                    stats[i].value.isEmpty ? ' ' : stats[i].value,
                    maxLines: 1,
                    style: type.sessionStat.copyWith(color: ink.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A row's change marker: accent and bold for an increase, muted otherwise.
class _Marker extends StatelessWidget {
  const _Marker({required this.text, required this.tone});

  final String text;
  final ReadyMarkerTone tone;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final accent = tone == ReadyMarkerTone.accent;
    return Text(
      text,
      maxLines: 1,
      style: context.type.meta.copyWith(
        color: accent ? ink.accent(context) : ink.muted,
        fontWeight: accent ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _NextLabel extends StatelessWidget {
  const _NextLabel();

  @override
  Widget build(BuildContext context) => Text(
    'Next',
    maxLines: 1,
    style: context.type.meta.copyWith(
      color: SessionInk.of(context).text,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// A 44 px text button: "Edit plan", "Start over", "Discard workout".
class _LinkButton extends StatelessWidget {
  const _LinkButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.small),
          overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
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

/// Start or Resume: Lift's Done button, same height, radius and type.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.subLabel,
    required this.height,
    required this.onPressed,
  });

  final String label;
  final String subLabel;
  final double height;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: '$label, $subLabel',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: Material(
          color: ink.primary,
          borderRadius: BorderRadius.circular(LiftView.doneRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    style: type.display.copyWith(
                      fontSize: LiftView.doneLabelSize,
                      color: ink.onPrimary,
                    ),
                  ),
                  Text(
                    subLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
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
      ),
    );
  }
}
