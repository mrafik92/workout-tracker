import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/home_providers.dart';

/// The overload card's week bars start with the first workout: week 1 is
/// the reference, so one logged program session gives one bar (W1, 0%).
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> logSession({required int week, required double kg}) async {
    final program = await db.programsDao.getAllPrograms();
    final wod = await db.programsDao.getWodTemplatesForPhase(
      (await db.programsDao.getPhasesForProgram(program.single.id)).single.id,
    );
    final exercise = (await db.exercisesDao.getAllExercises()).firstWhere(
      (e) => e.name == 'Test Bench',
    );
    final sessionId = await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime.now(),
        workoutName: 'WOD 1',
        wodTemplateId: Value(wod.single.id),
        weekNumber: Value(week),
      ),
    );
    await db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: exercise.id,
        setNumber: 1,
        reps: 5,
        weightKg: kg,
      ),
    );
  }

  Future<void> seedProgram() async {
    final programId = await db.programsDao.insertProgram(
      const ProgramsCompanion(name: Value('Test Program'), status: Value(0)),
    );
    final phaseId = await db.programsDao.insertPhase(
      ProgramPhasesCompanion(
        programId: Value(programId),
        phaseNumber: const Value(1),
        name: const Value('Phase 1'),
        durationWeeks: const Value(4),
      ),
    );
    await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(phaseId),
        wodNumber: const Value(1),
        name: const Value('WOD 1'),
      ),
    );
    await db.exercisesDao.insertExercise(
      ExercisesCompanion.insert(name: 'Test Bench'),
    );
  }

  Future<ProgressiveOverloadSummary> read() async {
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    return container.read(progressiveOverloadProvider.future);
  }

  test('one workout in week 1 gives one bar', () async {
    await seedProgram();
    await logSession(week: 1, kg: 60);
    final summary = await read();
    expect(summary.weekBars, hasLength(1));
    expect(summary.weekBars.single.week, 1);
    expect(summary.weekBars.single.pctGain, 0);
  });

  test('a second week adds its gain over week 1', () async {
    await seedProgram();
    await logSession(week: 1, kg: 60);
    await logSession(week: 2, kg: 66);
    final summary = await read();
    expect([for (final b in summary.weekBars) b.week], [1, 2]);
    expect(summary.weekBars.last.pctGain, greaterThan(0));
  });
}
