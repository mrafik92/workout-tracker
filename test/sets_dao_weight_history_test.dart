import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';

/// Regression for #17: the weight history kept the oldest sessions once a
/// lift had more than `limit` of them.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('returns the newest sessions, oldest first', () async {
    final bench = await db
        .into(db.exercises)
        .insert(ExercisesCompanion.insert(name: 'Bench Press'));
    final start = DateTime(2026, 1, 1, 18);
    for (var i = 0; i < 35; i++) {
      final sessionId = await db.sessionsDao.insertSession(
        WorkoutSessionsCompanion.insert(
          date: start.add(Duration(days: i)),
          workoutName: 'Push',
        ),
      );
      await db.setsDao.insertSet(
        WorkoutSetsCompanion.insert(
          sessionId: sessionId,
          exerciseId: bench,
          setNumber: 1,
          weightKg: 50.0 + i,
          reps: 5,
        ),
      );
    }

    final points = await db.setsDao.getWeightHistoryForExercise(bench);

    expect(points, hasLength(30));
    expect(points.first.date, start.add(const Duration(days: 5)));
    expect(points.last.date, start.add(const Duration(days: 34)));
    expect(points.first.maxWeightKg, 55.0);
    expect(points.last.maxWeightKg, 84.0);
    for (var i = 1; i < points.length; i++) {
      expect(points[i].date.isAfter(points[i - 1].date), isTrue);
    }
  });
}
