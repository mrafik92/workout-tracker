import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/exercise_muscle_seed.dart';
import 'package:workout_tracker/models/exercise_tracking_mode.dart';
import 'package:workout_tracker/utils/constants.dart';

/// Regression for #25: raw SQL read the legacy `is_timed` flag, so an
/// exercise whose `tracking_mode` alone says "timed" was treated as weighted.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('the SQL mode rule matches ExerciseTrackingMode.fromDb', () async {
    for (final raw in [null, 'weighted_reps', 'bodyweight_reps', 'timed', '?']) {
      for (final isTimed in [false, true]) {
        final row = await db
            .customSelect(
              'SELECT ${ExerciseTrackingMode.sqlOf('x')} AS mode '
              'FROM (SELECT ? AS tracking_mode, ? AS is_timed) x',
              variables: [
                raw == null ? const Variable(null) : Variable.withString(raw),
                Variable.withBool(isTimed),
              ],
            )
            .getSingle();
        expect(
          row.read<String>('mode'),
          ExerciseTrackingMode.fromDb(raw, isTimedFallback: isTimed).dbValue,
          reason: 'tracking_mode=$raw, is_timed=$isTimed',
        );
      }
    }
  });

  group('a timed exercise with is_timed = 0', () {
    late int plank;
    late int sessionId;
    final muscle = kTrainableMuscles.first;
    final now = DateTime.now();

    setUp(() async {
      plank = await db.exercisesDao.insertExercise(
        ExercisesCompanion.insert(
          name: 'Plank',
          trackingMode: const Value('timed'),
          isTimed: const Value(false),
        ),
      );
      await db.exercisesDao.setMusclesForExercise(plank, [
        ExerciseMuscleSeed.primary(muscle),
      ]);
      sessionId = await db.sessionsDao.insertSession(
        WorkoutSessionsCompanion.insert(
          date: now.subtract(const Duration(hours: 1)),
          workoutName: 'Core',
        ),
      );
      for (final (n, seconds) in [(1, 45), (2, 60)]) {
        await db.setsDao.insertSet(
          WorkoutSetsCompanion.insert(
            sessionId: sessionId,
            exerciseId: plank,
            setNumber: n,
            weightKg: 0,
            reps: 0,
            durationSeconds: Value(seconds),
          ),
        );
      }
    });

    test('has a duration record', () async {
      final record = (await db.setsDao.getAllPersonalRecords()).single;
      expect(record.trackingMode, ExerciseTrackingMode.timed);
      expect(record.isTimed, isTrue);
      expect(record.maxDurationSeconds, 60);
    });

    test('counts toward weekly muscle volume', () async {
      final rows = await db.muscleVolumeDao.getRollingMuscleEffectiveSets(
        now.subtract(const Duration(days: 7)),
        now.add(const Duration(days: 1)),
      );
      final row = rows.singleWhere((r) => r.muscle == muscle);
      expect(row.contributingSets, 2);
    });
  });
}
