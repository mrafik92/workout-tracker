import 'package:flutter/material.dart';

import '../../../models/personal_record_entry.dart';
import '../../../providers/session_providers.dart';
import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// One logged lift on the All lifts view: name, muscle and estimated 1RM
/// (or the tracking mode) underneath, the record on the right, and for
/// weighted lifts a flag to set or edit a goal. Tap opens the history, long
/// press asks to delete the record.
class LiftRecordRow extends StatelessWidget {
  const LiftRecordRow({
    super.key,
    required this.record,
    required this.primaryMuscle,
    required this.goal,
    required this.onTap,
    required this.onLongPress,
    required this.onSetGoal,
  });

  final PersonalRecordEntry record;
  final String primaryMuscle;
  final ExerciseLiftGoal? goal;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onSetGoal;

  /// The record as shown on the right: "62.5 kg", "12 reps" or "1:30".
  static String recordLabel(PersonalRecordEntry r) => r.isTimed
      ? fmtSeconds(r.maxDurationSeconds ?? 0)
      : r.isBodyweightReps
      ? '${r.maxReps ?? 0} reps'
      : '${fmtKg(r.maxWeightKg)} kg';

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final goal = this.goal;
    final detail = record.isWeightedReps
        ? 'Est. 1RM ~${fmtKg(record.estimatedOneRm)} kg'
        : record.isBodyweightReps
        ? 'Bodyweight'
        : 'Timed';
    // The goal gets its own line so it never wraps mid-phrase.
    final subtitle = [
      '$primaryMuscle · $detail',
      if (record.isWeightedReps && goal != null)
        'Goal ${fmtKg(goal.targetWeightKg)} kg × ${goal.targetReps}',
    ].join('\n');

    return ListRow(
      title: record.exerciseName,
      subtitle: subtitle,
      onTap: onTap,
      onLongPress: onLongPress,
      chevron: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(recordLabel(record), style: t.body),
          const SizedBox(width: AppSpace.xs),
          // Non-weighted lifts have no goal; keep the values aligned.
          if (record.isWeightedReps)
            IconAction.bare(
              icon: goal != null ? Icons.flag_rounded : Icons.outlined_flag,
              tooltip: goal != null ? 'Edit goal' : 'Set goal',
              onPressed: onSetGoal,
            )
          else
            const SizedBox(width: 40),
        ],
      ),
    );
  }
}
