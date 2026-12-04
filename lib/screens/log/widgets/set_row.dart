import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../models/weight_suggestion.dart';
import '../../../widgets/ui/ui.dart';
import '../models/session_models.dart';
import '../session_formatters.dart';
import 'numeric_keypad.dart';

/// Flex of the weight and the reps / duration column, shared by every row so
/// the columns line up (the reps field carries the ±1 stepper on the
/// current row, so it gets the larger share).
const int _kWeightFlex = 2;
const int _kSecondaryFlex = 3;

/// Width of the done-toggle column at the end of every row.
const double _kToggleSlot = 44;

/// One set (or circuit round) of an exercise: number, weight field, reps or
/// duration field, done toggle. The current row is editable, its first field
/// carries the accent focus ring and [doneControl] (a 44 [CheckCircleButton])
/// sits at its end; other rows show their values, dimmed until done, with a
/// read-only toggle. Done rows hand taps to [onEdit]; while the exercise is
/// active, a long press on an upcoming row calls [onSkip].
class SetRowItem extends StatelessWidget {
  final int setIndex;
  final bool isTimed;
  final ExerciseTrackingMode trackingMode;
  final bool isActive;
  final bool isDone;
  final bool isSkipped;
  final bool canSkip;
  final SetData data;
  final WeightSuggestion? suggestion;
  final void Function(SetData)? onChanged;
  final VoidCallback onSkip;
  final VoidCallback? onEdit;

  /// Trailing control of the current row (the done button). Null shows a
  /// read-only toggle reflecting [isDone].
  final Widget? doneControl;

  /// Key for the editable fields of the current row.
  final Key? inputKey;

  const SetRowItem({
    super.key,
    required this.setIndex,
    this.isTimed = false,
    ExerciseTrackingMode? trackingMode,
    required this.isActive, required this.isDone, required this.isSkipped,
    required this.canSkip, required this.data,
    this.suggestion,
    required this.onChanged, required this.onSkip, this.onEdit,
    this.doneControl,
    this.inputKey,
  }) : trackingMode = trackingMode ??
            (isTimed
                ? ExerciseTrackingMode.timed
                : ExerciseTrackingMode.weightedReps);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final editable = isActive && onChanged != null;

    final Widget fields;
    if (editable) {
      fields = SetRow(
        key: inputKey ?? ValueKey('srinput-$setIndex'),
        setNumber: setIndex + 1,
        isTimed: trackingMode == ExerciseTrackingMode.timed,
        trackingMode: trackingMode,
        data: data,
        suggestion: suggestion,
        onChanged: onChanged!,
      );
    } else if (isSkipped) {
      fields = SizedBox(
        height: 44,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Set skipped', style: t.meta),
        ),
      );
    } else {
      fields = _StaticFields(
        setNumber: setIndex + 1,
        mode: trackingMode,
        data: data,
        dim: !isDone,
        onTap: onEdit,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: canSkip ? onSkip : null,
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Row(children: [
          SizedBox(
            width: 24,
            child: Text(
              '${setIndex + 1}',
              style: isActive
                  ? t.body.copyWith(fontWeight: FontWeight.w700)
                  : t.meta.copyWith(color: isDone ? c.textMuted : c.textFaint),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: fields),
          const SizedBox(width: AppSpace.sm),
          SizedBox(
            width: _kToggleSlot,
            child: Center(
              child: doneControl ??
                  DoneToggle(
                    value: isDone && !isSkipped,
                    onChanged: null,
                    semanticLabel: 'Set ${setIndex + 1}',
                  ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The read-only value fields of a row that is not being edited.
class _StaticFields extends StatelessWidget {
  final int setNumber;
  final ExerciseTrackingMode mode;
  final SetData data;
  final bool dim;
  final VoidCallback? onTap;

  const _StaticFields({
    required this.setNumber,
    required this.mode,
    required this.data,
    required this.dim,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = mode == ExerciseTrackingMode.timed
        ? ValueField(
            value: data.durationSeconds > 0 ? fmtSec(data.durationSeconds) : '',
            dim: dim,
            onTap: onTap,
            semanticLabel: 'Duration, set $setNumber',
          )
        : ValueField(
            value: data.reps > 0 ? '${data.reps}' : '',
            unit: 'reps',
            dim: dim,
            onTap: onTap,
            semanticLabel: 'Reps, set $setNumber',
          );
    if (mode != ExerciseTrackingMode.weightedReps) return secondary;
    return Row(children: [
      Expanded(
        flex: _kWeightFlex,
        child: ValueField(
          value: data.weightKg > 0 ? fmtW(data.weightKg) : '',
          unit: 'kg',
          dim: dim,
          onTap: onTap,
          semanticLabel: 'Weight, set $setNumber',
        ),
      ),
      const SizedBox(width: AppSpace.sm),
      Expanded(flex: _kSecondaryFlex, child: secondary),
    ]);
  }
}

/// The editable fields of the current set: weight (opens the keypad, "Next"
/// moves on to reps), reps with ±1, or duration with ±5 s. The first field
/// carries the accent focus ring that marks the current set.
class SetRow extends StatefulWidget {
  final int setNumber;
  final bool isTimed;
  final ExerciseTrackingMode trackingMode;
  final SetData data;
  final WeightSuggestion? suggestion;
  final void Function(SetData) onChanged;

  const SetRow({
    super.key,
    required this.setNumber,
    this.isTimed = false,
    ExerciseTrackingMode? trackingMode,
    required this.data,
    this.suggestion,
    required this.onChanged,
  }) : trackingMode = trackingMode ??
            (isTimed
                ? ExerciseTrackingMode.timed
                : ExerciseTrackingMode.weightedReps);

  @override
  State<SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<SetRow> {
  static const _weightQuickAdjusts = [-2.5, -2.0, -1.0, 1.0, 2.0, 2.5];
  static const _repsQuickAdjusts = [-1.0, 1.0];
  static const _durationQuickAdjusts = [-15.0, -5.0, 5.0, 15.0];

  void _handleReps(int delta) {
    widget.onChanged(SetData(weightKg: widget.data.weightKg, reps: (widget.data.reps + delta).clamp(1, 999), rir: widget.data.rir));
  }

  void _handleDuration(int delta) {
    widget.onChanged(SetData(weightKg: widget.data.weightKg, reps: 0, durationSeconds: (widget.data.durationSeconds + delta).clamp(5, 3600), rir: widget.data.rir));
  }

  Future<void> _editWeight() async {
    final result = await showNumericKeypadSheet(
      context,
      title: 'Weight',
      subtitle: 'Set ${widget.setNumber}',
      initialValue: widget.data.weightKg,
      allowDecimal: true,
      unit: 'kg',
      quickAdjusts: _weightQuickAdjusts,
      min: 0,
      showNextButton: true,
    );
    if (result == null || !mounted) return;
    widget.onChanged(SetData(weightKg: result.value, reps: widget.data.reps, durationSeconds: widget.data.durationSeconds, rir: widget.data.rir));
    if (result.moveNext && mounted) {
      await Future.delayed(const Duration(milliseconds: 150));
      if (mounted) unawaited(_editSecondary());
    }
  }

  Future<void> _editSecondary() {
    return widget.isTimed ? _editDuration() : _editReps();
  }

  Future<void> _editReps() async {
    final result = await showNumericKeypadSheet(
      context,
      title: 'Reps',
      subtitle: 'Set ${widget.setNumber}',
      initialValue: widget.data.reps.toDouble(),
      allowDecimal: false,
      unit: 'reps',
      quickAdjusts: _repsQuickAdjusts,
      min: 1,
      max: 999,
    );
    if (result == null || !mounted) return;
    widget.onChanged(SetData(weightKg: widget.data.weightKg, reps: result.value.round(), rir: widget.data.rir));
  }

  Future<void> _editDuration() async {
    final result = await showNumericKeypadSheet(
      context,
      title: 'Duration',
      subtitle: 'Set ${widget.setNumber}',
      initialValue: widget.data.durationSeconds.toDouble(),
      allowDecimal: false,
      unit: 'sec',
      quickAdjusts: _durationQuickAdjusts,
      min: 5,
      max: 3600,
    );
    if (result == null || !mounted) return;
    widget.onChanged(SetData(weightKg: widget.data.weightKg, reps: 0, durationSeconds: result.value.round(), rir: widget.data.rir));
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.trackingMode;
    final n = widget.setNumber;
    final showWeight = mode == ExerciseTrackingMode.weightedReps;

    final secondary = mode == ExerciseTrackingMode.timed
        ? ValueField(
            value: fmtSec(widget.data.durationSeconds),
            focused: true,
            semanticLabel: 'Duration, set $n',
            onTap: _editDuration,
            onDecrement: () => _handleDuration(-5),
            onIncrement: () => _handleDuration(5),
          )
        : ValueField(
            value: '${widget.data.reps}',
            unit: 'reps',
            focused: !showWeight,
            semanticLabel: 'Reps, set $n',
            onTap: _editReps,
            onDecrement: () => _handleReps(-1),
            onIncrement: () => _handleReps(1),
          );

    if (!showWeight) return secondary;
    return Row(children: [
      Expanded(
        flex: _kWeightFlex,
        child: ValueField(
          value: fmtW(widget.data.weightKg),
          unit: 'kg',
          focused: true,
          semanticLabel: 'Weight, set $n',
          onTap: _editWeight,
        ),
      ),
      const SizedBox(width: AppSpace.sm),
      Expanded(flex: _kSecondaryFlex, child: secondary),
    ]);
  }
}
