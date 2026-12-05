import 'package:flutter/material.dart';

import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../utils/constants.dart';
import '../../../widgets/exercise_media.dart';
import '../../../widgets/ui/ui.dart';

/// One exercise in the exercise library: a still of its figure, the name
/// over one muted line
/// ("Chest · Weighted · also Triceps, Front Delts · custom"), and a quiet
/// merge action on the right. Archived exercises have a muted name. Tap
/// edits, long press deletes or archives.
///
/// Reads like the rows of the Progress tab's All lifts view and the
/// in-workout exercise library: primary muscle, then the tracking mode,
/// then any state as plain text.
class ExerciseLibraryRow extends StatelessWidget {
  const ExerciseLibraryRow({
    super.key,
    required this.exercise,
    required this.muscles,
    required this.onTap,
    required this.onMerge,
    required this.onLongPress,
  });

  final Exercise exercise;

  /// The exercise's active muscle rows (primary first). Empty when none.
  final List<ExerciseMuscle> muscles;
  final VoidCallback onTap;
  final VoidCallback onMerge;
  final VoidCallback onLongPress;

  /// The muted line under the name.
  static String metaLine(Exercise e, List<ExerciseMuscle> muscles) {
    final primary = muscles
        .where((m) => m.role == kMuscleRolePrimary)
        .map((m) => m.muscle)
        .firstOrNull;
    final secondary = [
      for (final m in muscles)
        if (m.role != kMuscleRolePrimary) m.muscle,
    ];
    final untracked =
        primary == null &&
        !e.muscleNeedsReview &&
        !kDefaultCardioExerciseNames.contains(e.name);
    return [
      ?primary,
      e.mode.shortLabel,
      if (secondary.isNotEmpty) 'also ${secondary.join(', ')}',
      if (untracked) 'muscles not set',
      if (e.muscleNeedsReview) 'muscles need review',
      if (e.canonicalKey == null) 'custom',
      if (e.archived) 'archived',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return ListRow(
      leading: ExerciseMedia.thumbnail(exercise: exercise),
      title: exercise.name,
      subtitle: metaLine(exercise, muscles),
      done: exercise.archived,
      onTap: onTap,
      onLongPress: onLongPress,
      trailing: IconAction.bare(
        icon: Icons.merge_type_rounded,
        tooltip: 'Merge into another exercise',
        onPressed: onMerge,
      ),
    );
  }
}
