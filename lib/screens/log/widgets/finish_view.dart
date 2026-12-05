import 'package:flutter/material.dart';

import '../../../models/exercise_tracking_mode.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/ui/count_up.dart';
import '../../../widgets/ui/state_flood.dart';

/// One set as the Finish view shows it: a top set, or a new best. Weights
/// are kg; a timed set uses [durationSeconds] (reps and weight are 0).
@immutable
class FinishSet {
  const FinishSet({
    required this.mode,
    this.weightKg = 0,
    this.reps = 0,
    this.durationSeconds = 0,
  });

  final ExerciseTrackingMode mode;
  final double weightKg;
  final int reps;
  final int durationSeconds;

  /// "82.5 kg × 8", "12 reps" (bodyweight with no added load) or "0:48".
  String get label => switch (mode) {
    ExerciseTrackingMode.timed => formatFinishClock(durationSeconds),
    ExerciseTrackingMode.bodyweightReps when weightKg <= 0 =>
      '$reps ${reps == 1 ? 'rep' : 'reps'}',
    _ => '${formatFinishKg(weightKg)} kg × $reps',
  };
}

/// What a [FinishChange] measures.
enum FinishChangeUnit { kg, reps, seconds }

/// The change of an exercise's top set since the last session of the same
/// workout: positive is better.
@immutable
class FinishChange {
  const FinishChange.weight(double kg)
    : unit = FinishChangeUnit.kg,
      amount = kg;
  const FinishChange.reps(int reps)
    : unit = FinishChangeUnit.reps,
      amount = reps * 1.0;
  const FinishChange.seconds(int seconds)
    : unit = FinishChangeUnit.seconds,
      amount = seconds * 1.0;

  final FinishChangeUnit unit;
  final double amount;

  bool get isUp => amount > 0;
  bool get isSame => amount == 0;

  /// "▲ 2.5 kg", "▼ 1 rep", "▲ 0:03", or "Same as last time".
  String get label {
    if (isSame) return 'Same as last time';
    final arrow = isUp ? '▲' : '▼';
    final size = amount.abs();
    final value = switch (unit) {
      FinishChangeUnit.kg => '${formatFinishKg(size)} kg',
      FinishChangeUnit.reps =>
        '${size.round()} ${size.round() == 1 ? 'rep' : 'reps'}',
      FinishChangeUnit.seconds => formatFinishClock(size.round()),
    };
    return '$arrow $value';
  }
}

/// One exercise row: its top set and the change since last time, or null
/// when there is no previous session to compare with.
@immutable
class FinishExercise {
  const FinishExercise({required this.name, required this.topSet, this.change});

  final String name;
  final FinishSet topSet;
  final FinishChange? change;
}

/// A new best set in this workout.
@immutable
class FinishBest {
  const FinishBest({required this.exerciseName, required this.set});

  final String exerciseName;
  final FinishSet set;
}

/// "82.5", "50", "2.5": kg with at most two decimals, no trailing zeros.
String formatFinishKg(double kg) {
  final fixed = kg.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// "0:48", "52:40", "1:05:00".
String formatFinishClock(int totalSeconds) {
  final s = totalSeconds.abs();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// "4.9 t" from a tonne up, "850 kg" below.
String formatFinishVolume(double kg) =>
    kg >= 1000 ? '${(kg / 1000).toStringAsFixed(1)} t' : '${kg.round()} kg';

/// The Finish stage (session spec §4 "Finish", design `finish.html`): the
/// workout's time, sets and volume as numerals, the change in volume against
/// the last session of the same workout, new bests in gold, one row per
/// exercise with its top set and change, and **Save workout** with "Back to
/// the workout" above it.
///
/// Presentational: data in, callbacks out. It sits on the iron ground (no
/// flood) and paints no background of its own; text and buttons take their
/// ink from [SessionInk.of]. The meaning colours (green increase, gold new
/// best) and the blue link come from `context.colors` in the session theme,
/// since [SessionInk] has no meaning colours. A drop (volume or a top set) is
/// written in muted ink, not red: the session's red is under 4.5:1 as small
/// text on iron.
///
/// The header, numerals and exercise rows scroll; the two buttons stay at
/// the bottom. [rir] is an optional slot for the last set's RIR row, shown
/// under the stats so it is visible without scrolling.
///
/// Motion (motion spec §5 "Finish"): time, sets and volume count up from
/// zero once through [CountUp] (`count`, `weight`) and end on exactly the
/// values above; then the lines under them (the volume change, new bests
/// and exercise rows) fade in, [AppMotion.stagger] apart, each over
/// [AppMotion.settle]. The [rir] row and the buttons are there and live
/// from the first frame. Under reduced motion everything shows at once.
class FinishView extends StatefulWidget {
  const FinishView({
    super.key,
    required this.workoutName,
    this.detail,
    required this.elapsed,
    required this.sets,
    required this.volumeKg,
    this.volumeChangePercent,
    this.newBests = const [],
    this.exercises = const [],
    this.rir,
    required this.onBack,
    required this.onSave,
    this.saving = false,
  });

  /// "Push day A". Heads the view and names the last session.
  final String workoutName;

  /// Optional detail after the name, e.g. "week 3".
  final String? detail;

  /// Time from the start of the workout.
  final Duration elapsed;

  /// Logged sets.
  final int sets;

  /// Total volume, kg.
  final double volumeKg;

  /// The change in volume against the last session of the same workout, in
  /// percent (6.2 means 6.2% up); null when there is none.
  final double? volumeChangePercent;

  final List<FinishBest> newBests;
  final List<FinishExercise> exercises;

  /// The last set's RIR row (built by the stage host), or null.
  final Widget? rir;

  /// "Back to the workout".
  final VoidCallback onBack;

  /// "Save workout".
  final VoidCallback onSave;

  /// While true, Save shows "Saving…" and both buttons are disabled.
  final bool saving;

  /// The most lines that fade in one after another; the rest come with
  /// the last of them.
  static const int maxStaggered = 8;

  /// From the first frame until the count-up has ended and the last line
  /// has faded in.
  static Duration get revealDuration =>
      AppMotion.count + AppMotion.stagger * maxStaggered + AppMotion.settle;

  @override
  State<FinishView> createState() => _FinishViewState();
}

class _FinishViewState extends State<FinishView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: FinishView.revealDuration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _reveal.value = 1;
    } else {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// The [index]th line under the numerals, fading in after the count-up.
  Widget _line(int index, Widget child) {
    final total = FinishView.revealDuration.inMicroseconds;
    final begin =
        (AppMotion.count +
                AppMotion.stagger * index.clamp(0, FinishView.maxStaggered))
            .inMicroseconds /
        total;
    final end = begin + AppMotion.settle.inMicroseconds / total;
    return FadeTransition(
      opacity: _reveal.drive(
        CurveTween(
          curve: Interval(begin, end.clamp(0.0, 1.0), curve: AppMotion.weight),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final colors = context.colors;
    final inset = MediaQuery.paddingOf(context);

    final changeLine = _volumeChangeLine(context);
    final newBests = widget.newBests;
    final exercises = widget.exercises;
    final rir = widget.rir;
    final saving = widget.saving;
    var lines = 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        inset.bottom > 0 ? inset.bottom : AppSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(top: inset.top + AppSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.detail == null
                        ? widget.workoutName
                        : '${widget.workoutName} · ${widget.detail}',
                    style: type.meta.copyWith(color: ink.muted),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Workout done',
                    style: type.display.copyWith(color: ink.text),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _Stat(
                          label: 'Time',
                          value: widget.elapsed.inSeconds,
                          format: (n) => formatFinishClock(n.round()),
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: _Stat(
                          label: 'Sets',
                          value: widget.sets,
                          format: (n) => '${n.round()}',
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: _Stat(
                          label: 'Volume',
                          value: widget.volumeKg,
                          format: (n) => formatFinishVolume(n.toDouble()),
                        ),
                      ),
                    ],
                  ),
                  if (changeLine != null) ...[
                    const SizedBox(height: AppSpace.md),
                    _line(lines++, changeLine),
                  ],
                  if (newBests.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.lg),
                    _line(lines++, _NewBests(bests: newBests)),
                  ],
                  if (rir != null) ...[
                    const SizedBox(height: AppSpace.lg),
                    rir,
                  ],
                  if (exercises.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.lg + AppSpace.xs),
                    for (final e in exercises)
                      _line(
                        lines++,
                        _ExerciseRow(exercise: e, divider: colors.divider),
                      ),
                  ],
                  const SizedBox(height: AppSpace.lg),
                ],
              ),
            ),
          ),
          Center(child: _BackLink(onTap: saving ? null : widget.onBack)),
          const SizedBox(height: AppSpace.sm),
          _SaveButton(saving: saving, onTap: saving ? null : widget.onSave),
        ],
      ),
    );
  }

  Widget? _volumeChangeLine(BuildContext context) {
    final change = widget.volumeChangePercent;
    if (change == null) return null;
    final ink = SessionInk.of(context);
    final base = context.type.body.copyWith(fontWeight: FontWeight.w600);
    final rounded = double.parse(change.abs().toStringAsFixed(1));
    if (rounded == 0) {
      return Text(
        'Same volume as your last ${widget.workoutName}',
        style: base.copyWith(color: ink.muted),
      );
    }
    final up = change > 0;
    return Text(
      '${up ? '▲' : '▼'} ${rounded.toStringAsFixed(1)}% volume on your last '
      '${widget.workoutName}',
      style: base.copyWith(color: up ? context.colors.success : ink.muted),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.format});

  final String label;

  /// The end value; [format] shows it and every step of the count-up.
  final num value;
  final String Function(num value) format;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: type.meta.copyWith(color: ink.muted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: CountUp(
            value: value,
            format: format,
            style: type.sessionStat.copyWith(color: ink.text),
          ),
        ),
      ],
    );
  }
}

class _NewBests extends StatelessWidget {
  const _NewBests({required this.bests});

  final List<FinishBest> bests;

  @override
  Widget build(BuildContext context) {
    final gold = context.colors.gold;
    final style = context.type.body.copyWith(
      color: gold,
      fontWeight: FontWeight.w700,
    );
    String line(FinishBest b) => '${b.exerciseName} ${b.set.label}';
    final count = bests.length;
    final head = count == 1
        ? '1 new best · ${line(bests.first)}'
        : '$count new bests';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.star_rounded, size: 20, color: gold),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Text(head, style: style)),
          ],
        ),
        if (count > 1)
          for (final b in bests)
            Padding(
              padding: const EdgeInsets.only(
                left: 20 + AppSpace.sm,
                top: AppSpace.xs,
              ),
              child: Text(line(b), style: style),
            ),
      ],
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.exercise, required this.divider});

  final FinishExercise exercise;
  final Color divider;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final top = exercise.topSet;
    final change = exercise.change;
    final prefix = top.mode == ExerciseTrackingMode.timed
        ? 'Longest hold'
        : 'Top set';

    final Widget trailing;
    if (change == null) {
      trailing = Text(
        'First time',
        style: type.meta.copyWith(color: ink.muted),
      );
    } else if (change.isUp) {
      trailing = Text(
        change.label,
        style: type.meta.copyWith(
          color: context.colors.success,
          fontWeight: FontWeight.w700,
        ),
      );
    } else {
      trailing = Text(
        change.label,
        style: type.meta.copyWith(
          color: ink.muted,
          fontWeight: change.isSame ? FontWeight.w500 : FontWeight.w700,
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  exercise.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.body.copyWith(
                    color: ink.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$prefix ${top.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.meta.copyWith(color: ink.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),
          trailing,
        ],
      ),
    );
  }
}

class _BackLink extends StatelessWidget {
  const _BackLink({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final colors = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.small),
        overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            child: Center(
              widthFactor: 1,
              child: Text(
                'Back to the workout',
                style: context.type.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: onTap == null ? ink.muted : colors.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saving, required this.onTap});

  final bool saving;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final label = context.type.headline.copyWith(
      color: ink.onPrimary,
      fontWeight: FontWeight.w800,
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: ink.primary,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          overlayColor: WidgetStatePropertyAll(
            ink.onPrimary.withValues(alpha: 0.12),
          ),
          child: SizedBox(
            height: 64,
            child: Center(
              child: saving
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ink.onPrimary,
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Text('Saving…', style: label),
                      ],
                    )
                  : Text('Save workout', style: label),
            ),
          ),
        ),
      ),
    );
  }
}
