import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import 'database_provider.dart';
import 'data_changes_provider.dart';

final exercisesProvider = StreamProvider<List<Exercise>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.exercisesDao.watchAllExercises();
});

final allExercisesIncludingArchivedProvider =
    StreamProvider<List<Exercise>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.exercisesDao.watchAllExercisesIncludingArchived();
});

/// Reactive map: exerciseId → active [ExerciseMuscle] rows (primary first).
/// Empty list means no muscle assigned for that exercise.
final exerciseMuscleMapProvider =
    StreamProvider<Map<int, List<ExerciseMuscle>>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.exercisesDao.watchAllMuscleAssignmentMap();
});

/// Exercises still flagged as needing a muscle-assignment review
/// (FR-016/FR-017) — either the v20 migration guessed ambiguously or the
/// athlete has not assigned muscles yet.
final exercisesNeedingMuscleReviewProvider =
    FutureProvider<List<Exercise>>((ref) {
  ref.refreshOn(const [DataScope.exercises]);
  final db = ref.watch(databaseProvider);
  return db.exercisesDao.getExercisesNeedingMuscleReview();
});

final variationsForExerciseProvider = FutureProvider.family<List<Exercise>, int>((
  ref,
  exerciseId,
) {
  ref.refreshOn(const [DataScope.exercises]);
  final db = ref.watch(databaseProvider);
  return db.exerciseVariationsDao.getVariations(exerciseId);
});

/// One exercise, following edits (its figure, "Moves like", attached
/// picture). Null when it does not exist.
final exerciseProvider = StreamProvider.family<Exercise?, int>((ref, id) {
  final db = ref.watch(databaseProvider);
  return db.exercisesDao.watchExercise(id);
});
