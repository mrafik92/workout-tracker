import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';

/// #38: a finished workout is saved atomically — the session row and all of
/// its sets commit together, or nothing is written.
void main() {
  late AppDatabase db;
  late int exerciseId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    exerciseId = await db.exercisesDao.insertExercise(
      ExercisesCompanion.insert(name: 'Back Squat'),
    );
  });

  tearDown(() => db.close());

  WorkoutSessionsCompanion session() => WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 12, 4),
        workoutName: 'Lower A',
      );

  WorkoutSetsCompanion set(int sessionId, int number, {int? exercise}) =>
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: exercise ?? exerciseId,
        setNumber: number,
        reps: 5,
        weightKg: 100,
      );

  Future<int> count(String table) async => (await db
          .customSelect('SELECT COUNT(*) AS c FROM $table')
          .getSingle())
      .read<int>('c');

  test('saves the session and every set', () async {
    final id = await db.sessionsDao.saveCompletedSession(
      session(),
      (sessionId) => [set(sessionId, 1), set(sessionId, 2)],
    );

    expect(await count('workout_sessions'), 1);
    final sets = await db.setsDao.getSetsForSession(id);
    expect(sets.map((s) => s.setNumber), [1, 2]);
  });

  test('a failing set insert rolls back the session and earlier sets',
      () async {
    await expectLater(
      db.sessionsDao.saveCompletedSession(
        session(),
        // Set 2 points at an exercise that doesn't exist: the foreign key
        // check fails after the session and set 1 were already inserted.
        (sessionId) => [set(sessionId, 1), set(sessionId, 2, exercise: 9999)],
      ),
      throwsA(anything),
    );

    expect(await count('workout_sessions'), 0);
    expect(await count('workout_sets'), 0);
  });
}
