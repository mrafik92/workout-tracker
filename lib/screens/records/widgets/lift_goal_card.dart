import 'package:flutter/material.dart';

import '../../../models/personal_record_entry.dart';
import '../../../providers/session_providers.dart';
import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// One pinned lift goal: the lift as the card label with "Edit", the
/// estimated weight at the target reps over the target, a progress bar and
/// one meta line. A reached goal carries a green "Reached" badge and a green
/// bar. Tapping the card opens the lift's history.
class LiftGoalCard extends StatelessWidget {
  const LiftGoalCard({
    super.key,
    required this.exerciseName,
    required this.primaryMuscle,
    required this.goal,
    required this.pr,
    required this.onEditGoal,
    required this.onOpenHistory,
  });

  final String exerciseName;
  final String primaryMuscle;
  final ExerciseLiftGoal goal;

  /// The lift's record; null when it has never been logged.
  final PersonalRecordEntry? pr;
  final VoidCallback onEditGoal;
  final VoidCallback onOpenHistory;

  /// Epley estimate of the weight liftable for [reps], rounded to 0.5 kg.
  static double estimateForReps(double oneRm, int reps) {
    if (reps <= 1) return (oneRm * 2).round() / 2.0;
    return ((oneRm / (1.0 + reps / 30.0)) * 2).round() / 2.0;
  }

  @override
  Widget build(BuildContext context) {
    final pr = this.pr;
    final reps = goal.targetReps;
    final currentOneRm = pr?.estimatedOneRm ?? 0.0;
    final current = currentOneRm > 0
        ? estimateForReps(currentOneRm, reps)
        : 0.0;
    final rawPct = goal.targetWeightKg > 0
        ? current / goal.targetWeightKg
        : 0.0;
    final pct = (rawPct * 100).round().clamp(0, 100);
    final achieved =
        current >= goal.targetWeightKg ||
        (pr != null && pr.maxWeightKg >= goal.targetWeightKg && reps == 1);
    final remainingKg = (goal.targetWeightKg - current).clamp(0.0, 999.0);
    final logged = pr != null && current > 0;

    final meta = !logged
        ? 'Not logged yet · $primaryMuscle'
        : achieved
        ? 'Est. ${reps}RM · heaviest set ${fmtKg(pr.maxWeightKg)} kg'
        : 'Est. ${reps}RM · $pct% · ${fmtKg(remainingKg)} kg to go';

    return AppCard(
      onTap: onOpenHistory,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.sm,
        children: [
          CardHeader(
            label: exerciseName,
            trailing: TextAction(label: 'Edit', onPressed: onEditGoal),
          ),
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  value: logged ? fmtKg(current) : '–',
                  unit: '/ ${fmtKg(goal.targetWeightKg)} kg × $reps',
                ),
              ),
              if (achieved)
                const StatusBadge(label: 'Reached', tone: BadgeTone.success),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          achieved
              ? const ProgressBar.complete(value: 1)
              : ProgressBar(value: rawPct),
          Text(meta, style: context.type.meta),
        ],
      ),
    );
  }
}
