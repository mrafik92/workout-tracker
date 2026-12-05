import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/settings/program_list_screen.dart';
import 'package:workout_tracker/screens/settings/program_setup_screen.dart';
import 'package:workout_tracker/screens/settings/wod_exercise_setup_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// The program-building screens after the UI rework: they show each
/// prescription as one line, group circuits, and keep their actions.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppThemeData.dark(), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  /// A program with one phase; returns (program, phaseId).
  Future<(Program, int)> seedProgram({int status = 2, int weeks = 6}) async {
    final id = await db.programsDao.insertProgram(
      ProgramsCompanion(
        name: const Value('Test Program'),
        status: Value(status),
      ),
    );
    final phaseId = await db.programsDao.insertPhase(
      ProgramPhasesCompanion(
        programId: Value(id),
        phaseNumber: const Value(1),
        name: const Value('Main'),
        durationWeeks: Value(weeks),
      ),
    );
    final program = (await db.programsDao.getAllPrograms()).firstWhere(
      (p) => p.id == id,
    );
    return (program, phaseId);
  }

  Future<int> seedExercise(String name, {String? mode}) => db
      .into(db.exercises)
      .insert(
        ExercisesCompanion.insert(
          name: name,
          trackingMode: mode == null ? const Value.absent() : Value(mode),
        ),
      );

  /// A workout with a bench press (3 × 8–10, RIR 2, 90 s rest), a timed
  /// plank (3 × 30 s) and a "Finisher" circuit of push ups.
  Future<int> seedWod(int phaseId) async {
    final wodId = await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(phaseId),
        wodNumber: const Value(1),
        name: const Value('Push Day A'),
      ),
    );
    final bench = await seedExercise('Bench Press');
    final plank = await seedExercise('Plank', mode: 'timed');
    final pushUp = await seedExercise('Push Up', mode: 'bodyweight_reps');
    await db.programsDao.insertWodTemplateExercise(
      WodTemplateExercisesCompanion(
        wodTemplateId: Value(wodId),
        exerciseId: Value(bench),
        sortOrder: const Value(1),
        targetSets: const Value(3),
        repRangeMin: const Value(8),
        repRangeMax: const Value(10),
        targetRir: const Value(2),
        restBetweenSetsSeconds: const Value(90),
      ),
    );
    await db.programsDao.insertWodTemplateExercise(
      WodTemplateExercisesCompanion(
        wodTemplateId: Value(wodId),
        exerciseId: Value(plank),
        sortOrder: const Value(2),
        targetSets: const Value(3),
        repRangeMin: const Value(30),
        repRangeMax: const Value(30),
      ),
    );
    final groupId = await db.programsDao.insertGroup(
      WodExerciseGroupsCompanion(
        wodTemplateId: Value(wodId),
        sortOrder: const Value(3),
        name: const Value('Finisher'),
        rounds: const Value(3),
        restBetweenExercisesSeconds: const Value(0),
        restBetweenRoundsSeconds: const Value(90),
      ),
    );
    await db.programsDao.insertWodTemplateExercise(
      WodTemplateExercisesCompanion(
        wodTemplateId: Value(wodId),
        exerciseId: Value(pushUp),
        groupId: Value(groupId),
        sortOrder: const Value(1),
        targetSets: const Value(1),
        repRangeMin: const Value(12),
        repRangeMax: const Value(12),
      ),
    );
    return wodId;
  }

  testWidgets('program list shows the active badge, week and New program', (
    tester,
  ) async {
    await seedProgram(status: 0);
    await pump(tester, const ProgramListScreen());

    expect(find.text('Programs'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('Test Program'), findsOneWidget);
    expect(find.text('6 weeks'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('New program'), findsOneWidget);
    expect(find.byTooltip('Delete program'), findsOneWidget);

    // Delete asks first, with a red confirm.
    await tester.tap(find.byTooltip('Delete program'));
    await tester.pumpAndSettle();
    expect(find.text('Delete program?'), findsOneWidget);
    expect(find.text('Delete active program'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Test Program'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('program overview reads each prescription and groups circuits', (
    tester,
  ) async {
    final (program, phaseId) = await seedProgram(status: 0);
    await seedWod(phaseId);
    await pump(tester, ProgramSetupScreen(existingProgram: program));

    expect(find.text('Active · 6 weeks'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Analyze volume'), findsOneWidget);
    expect(find.text('Push Day A'), findsOneWidget);
    expect(find.text('3 exercises'), findsOneWidget);
    expect(find.text('3 × 8–10 · RIR 2'), findsOneWidget);
    expect(find.text('3 × 30 s'), findsOneWidget);
    expect(find.text('FINISHER'), findsOneWidget);
    expect(find.text('3 rounds'), findsOneWidget);
    expect(find.text('12 reps'), findsOneWidget);
    expect(find.text('Restart program'), findsOneWidget);

    // Edit mode: name and duration fields, Done as the one primary action.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('6 weeks'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('7 weeks'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('New workout'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final phases = await db.programsDao.getPhasesForProgram(program.id);
    expect(phases.first.durationWeeks, 7);
    await unmount(tester);
  });

  testWidgets('a new workout shows its exercises after they are added', (
    tester,
  ) async {
    // Regression: the card of a workout created with "New workout" kept
    // reading "No exercises yet" after exercises were added to it.
    final (program, phaseId) = await seedProgram();
    final bench = await seedExercise('Bench Press');
    await pump(
      tester,
      ProgramSetupScreen(existingProgram: program, initialReadOnly: false),
    );

    await tester.tap(find.text('New workout'));
    await tester.pumpAndSettle();
    expect(find.text('New workout'), findsWidgets);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.byType(WodExerciseSetupScreen), findsOneWidget);

    final wod = (await db.programsDao.getWodTemplatesForPhase(phaseId)).single;
    await db.programsDao.insertWodTemplateExercise(
      WodTemplateExercisesCompanion(
        wodTemplateId: Value(wod.id),
        exerciseId: Value(bench),
        sortOrder: const Value(1),
        targetSets: const Value(3),
        repRangeMin: const Value(10),
        repRangeMax: const Value(12),
      ),
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(WodExerciseSetupScreen), findsNothing);
    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('No exercises yet'), findsNothing);
    await unmount(tester);
  });

  Future<int> seedEmptyWod(int phaseId, int number, String name) =>
      db.programsDao.insertWodTemplate(
        WodTemplatesCompanion(
          phaseId: Value(phaseId),
          wodNumber: Value(number),
          name: Value(name),
        ),
      );

  testWidgets('a workout is deleted from its card, after a confirm', (
    tester,
  ) async {
    // Regression: the program screen had no way to delete a workout.
    final (program, phaseId) = await seedProgram(status: 0);
    final wodId = await seedWod(phaseId);
    await seedEmptyWod(phaseId, 2, 'WOD 2');
    SharedPreferences.setMockInitialValues({'workout_progress_$wodId': '{}'});
    await pump(tester, ProgramSetupScreen(existingProgram: program));

    // Read-only overview: no delete.
    expect(find.byTooltip('Delete workout'), findsNothing);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete workout'), findsNWidgets(2));

    // Cancel keeps it.
    await tester.tap(find.byTooltip('Delete workout').first);
    await tester.pumpAndSettle();
    expect(find.text('Delete workout?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Push Day A'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete workout').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Push Day A'), findsNothing);
    final wods = await db.programsDao.getWodTemplatesForPhase(phaseId);
    expect(wods.map((w) => (w.name, w.wodNumber)), [('WOD 2', 1)]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('workout_progress_$wodId'), isFalse);
    await unmount(tester);
  });

  testWidgets('a workout card swiped left is deleted, after a confirm', (
    tester,
  ) async {
    final (program, phaseId) = await seedProgram();
    await seedEmptyWod(phaseId, 1, 'WOD 1');
    await seedEmptyWod(phaseId, 2, 'WOD 2');
    await pump(
      tester,
      ProgramSetupScreen(existingProgram: program, initialReadOnly: false),
    );

    await tester.drag(find.text('WOD 1'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete workout?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('WOD 1'), findsNothing);
    expect(find.text('WOD 2'), findsOneWidget);
    final wods = await db.programsDao.getWodTemplatesForPhase(phaseId);
    expect(wods.map((w) => (w.name, w.wodNumber)), [('WOD 2', 1)]);
    await unmount(tester);
  });

  testWidgets('workout setup shows prescriptions and edits in a sheet', (
    tester,
  ) async {
    final (_, phaseId) = await seedProgram();
    final wodId = await seedWod(phaseId);
    await pump(tester, WodExerciseSetupScreen(wodTemplateId: wodId));

    expect(find.text('Push Day A'), findsOneWidget);
    expect(find.text('3 sets · 8–10 reps · RIR 2 · 90 s rest'), findsOneWidget);
    expect(find.text('3 sets · 30 s'), findsOneWidget);
    expect(
      find.text(
        'Circuit · 3 rounds · no rest between exercises · 90 s between rounds',
      ),
      findsOneWidget,
    );
    expect(find.text('12 reps'), findsOneWidget);
    expect(find.text('Add to workout'), findsOneWidget);

    // Tapping an exercise opens its settings; sets step and save.
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
    expect(find.text('Sets'), findsOneWidget);
    expect(find.text('Target reps'), findsOneWidget);
    expect(find.text('3 sets'), findsOneWidget);
    await tester.tap(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byIcon(Icons.add_rounded),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('4 sets'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 sets · 8–10 reps · RIR 2'), findsOneWidget);

    // Removing a circuit asks first.
    await tester.tap(find.byTooltip('Delete circuit'));
    await tester.pumpAndSettle();
    expect(find.text('Delete circuit?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Finisher'), findsOneWidget);
    await unmount(tester);
  });
}
