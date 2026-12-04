import 'package:flutter/material.dart';

import '../../../database/app_database.dart';
import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// Estimated rep maxes (1, 3, 5, 8, 10, 12 reps) from an estimated 1RM,
/// each with the heaviest logged set of at least that many reps. A plain
/// list of rows in one card; put a [GroupLabel] above it.
class RepMaxList extends StatelessWidget {
  const RepMaxList({
    super.key,
    required this.estimatedOneRm,
    required this.sets,
  });

  final double estimatedOneRm;

  /// Every logged set of the lift (weight and reps above zero).
  final List<WorkoutSet> sets;

  static const repTargets = [1, 3, 5, 8, 10, 12];

  double _estimatedForReps(int reps) {
    if (reps <= 1) return (estimatedOneRm * 2).round() / 2.0;
    final raw = estimatedOneRm / (1.0 + reps / 30.0);
    return (raw * 2).round() / 2.0;
  }

  WorkoutSet? _actualBestForReps(int minReps) {
    WorkoutSet? best;
    for (final s in sets) {
      if (s.reps >= minReps && s.weightKg > 0) {
        if (best == null ||
            s.weightKg > best.weightKg ||
            (s.weightKg == best.weightKg && s.reps > best.reps)) {
          best = s;
        }
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppCard.rows(
      children: [
        for (final r in repTargets)
          Builder(
            builder: (context) {
              final best = _actualBestForReps(r);
              return ListRow(
                title: r == 1 ? '1 rep' : '$r reps',
                subtitle: best != null
                    ? 'Best logged ${fmtKg(best.weightKg)} kg × ${best.reps}'
                    : 'Not logged yet',
                trailing: Text(
                  '~${fmtKg(_estimatedForReps(r))} kg',
                  style: t.body,
                ),
              );
            },
          ),
      ],
    );
  }
}
