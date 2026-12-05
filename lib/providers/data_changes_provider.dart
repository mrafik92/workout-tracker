import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import 'database_provider.dart';

/// Groups of tables that derived providers depend on (#43).
enum DataScope {
  /// Logged workouts: sessions and their sets.
  sessions,

  /// Programs, phases, workouts (incl. flash workouts) and their exercises.
  programs,

  /// The exercise library: exercises, muscles, variations, per-user settings.
  exercises,

  /// Supplements / daily tasks and their completions.
  dailyTasks,

  /// Challenges, attempts and milestones.
  challenges,

  /// Timed fasts and logged fast days (schema v32).
  fasting;

  Iterable<TableInfo> tablesOf(AppDatabase db) => switch (this) {
        sessions => [db.workoutSessions, db.workoutSets],
        programs => [
            db.programs,
            db.programPhases,
            db.wodTemplates,
            db.wodExerciseGroups,
            db.wodTemplateExercises,
          ],
        exercises => [
            db.exercises,
            db.exerciseMuscles,
            db.exerciseVariations,
            db.userExerciseSettings,
          ],
        dailyTasks => [db.dailyTasks, db.dailyTaskCompletions],
        challenges => [
            db.challenges,
            db.challengeAttempts,
            db.challengeMilestones,
          ],
        fasting => [db.fasts, db.fastingDays],
      };
}

/// Ticks (1, 2, 3, …) after every committed Drift write to a table in the
/// scope. Derived providers listen to it through [RefreshOnDataChanges]
/// instead of relying on screens to call `ref.invalidate` after each write.
final dataChangesProvider =
    StreamProvider.family<int, DataScope>((ref, scope) {
  final db = ref.watch(databaseProvider);
  var ticks = 0;
  return db
      .tableUpdates(TableUpdateQuery.onAllTables(scope.tablesOf(db)))
      .map((_) => ++ticks);
});

extension RefreshOnDataChanges on Ref {
  /// Re-runs this provider whenever a table in one of [scopes] changes.
  ///
  /// Uses `invalidateSelf`, so listeners see a refresh that keeps the last
  /// value (like the manual `ref.invalidate` calls it replaces), not a reload
  /// that would flash a loading state.
  void refreshOn(Iterable<DataScope> scopes) {
    for (final scope in scopes) {
      listen(dataChangesProvider(scope), (_, _) => invalidateSelf());
    }
  }
}
