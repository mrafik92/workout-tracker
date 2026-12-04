// The exercise library row's one muted line: muscle, tracking mode and
// state as plain text (UI rework 10).

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/screens/settings/widgets/exercise_library_row.dart';
import 'package:workout_tracker/utils/constants.dart';

Exercise _exercise({
  String name = 'Bench Press',
  String trackingMode = 'weighted_reps',
  bool archived = false,
  bool needsReview = false,
  String? canonicalKey = 'bench_press',
}) => Exercise(
  id: 1,
  name: name,
  category: 'Chest',
  isTimed: trackingMode == 'timed',
  trackingMode: trackingMode,
  archived: archived,
  deprecated: false,
  muscleNeedsReview: needsReview,
  canonicalKey: canonicalKey,
  syncId: 's',
  updatedAt: DateTime.utc(2026),
);

ExerciseMuscle _muscle(String muscle, String role, int order) => ExerciseMuscle(
  syncId: 'm$order',
  updatedAt: DateTime.utc(2026),
  id: order,
  exerciseId: 1,
  muscle: muscle,
  sortOrder: order,
  role: role,
  isActive: true,
);

void main() {
  test('primary muscle, mode, then secondaries', () {
    final line = ExerciseLibraryRow.metaLine(_exercise(), [
      _muscle('Chest', kMuscleRolePrimary, 0),
      _muscle('Triceps', kMuscleRoleSecondary, 1),
      _muscle('Front Delts', kMuscleRoleSecondary, 2),
    ]);
    expect(line, 'Chest · Weighted · also Triceps, Front Delts');
  });

  test('states are plain words: muscles not set, custom, archived', () {
    final line = ExerciseLibraryRow.metaLine(
      _exercise(trackingMode: 'timed', archived: true, canonicalKey: null),
      const [],
    );
    expect(line, 'Timed · muscles not set · custom · archived');
  });

  test('needs review replaces "muscles not set"', () {
    final line = ExerciseLibraryRow.metaLine(
      _exercise(needsReview: true),
      const [],
    );
    expect(line, 'Weighted · muscles need review');
  });

  test('default cardio exercises are not flagged as missing muscles', () {
    final line = ExerciseLibraryRow.metaLine(
      _exercise(name: kDefaultCardioExerciseNames.first),
      const [],
    );
    expect(line, 'Weighted');
  });
}
