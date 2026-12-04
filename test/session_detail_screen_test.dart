import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/history/session_detail_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Session detail shows each set by its exercise's tracking mode, and the
/// edit sheet saves a bodyweight set (which has no weight).
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<int> addExercise(String name, String mode) => db
      .into(db.exercises)
      .insert(
        ExercisesCompanion.insert(
          name: name,
          trackingMode: Value(mode),
          isTimed: Value(mode == 'timed'),
        ),
      );

  Future<WorkoutSession> seed() async {
    final bench = await addExercise('Bench Press', 'weighted_reps');
    final pushUp = await addExercise('Push Up', 'bodyweight_reps');
    final plank = await addExercise('Plank', 'timed');
    final sessionId = await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 12, 1, 18),
        workoutName: 'Mixed Day',
      ),
    );
    Future<void> set(
      int exerciseId,
      int n, {
      double kg = 0,
      int reps = 0,
      int? seconds,
      double? rir,
    }) => db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: exerciseId,
        setNumber: n,
        weightKg: kg,
        reps: reps,
        durationSeconds: Value(seconds),
        rir: Value(rir),
      ),
    );
    await set(bench, 1, kg: 80, reps: 8, rir: 2);
    await set(bench, 2, kg: 70, reps: 10);
    await set(pushUp, 1, reps: 15);
    await set(plank, 1, seconds: 45);
    return (await db.sessionsDao.getAllSessions()).single;
  }

  Future<void> pump(WidgetTester tester, WorkoutSession session) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: SessionDetailScreen(session: session),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('sets read by tracking mode, with RIR and one PR badge', (
    tester,
  ) async {
    final session = await seed();
    await pump(tester, session);

    expect(find.text('Mixed Day'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);
    // Weighted: weight × reps; bodyweight: reps only; timed: a duration.
    expect(find.textContaining('80 kg × 8'), findsOneWidget);
    expect(find.textContaining('RIR 2'), findsOneWidget);
    expect(find.textContaining('15 reps'), findsOneWidget);
    expect(find.textContaining(RegExp(r'(^|\s)0 kg')), findsNothing);
    expect(find.textContaining('0:45'), findsOneWidget);
    // Each exercise's record, by its tracking mode: 80 kg on Bench Press,
    // 15 reps of Push Up and the 45 s Plank.
    expect(find.byType(StatusBadge), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('a PR on an archived exercise counts and shows a badge', (
    tester,
  ) async {
    // Regression (#21): the badges skipped archived exercises while the PR
    // count included them, so the stat said 2 and one badge showed.
    final session = await seed();
    final row = await addExercise('Old Row', 'weighted_reps');
    await db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: session.id,
        exerciseId: row,
        setNumber: 1,
        weightKg: 60,
        reps: 8,
      ),
    );
    await (db.update(db.exercises)..where((e) => e.id.equals(row))).write(
      const ExercisesCompanion(archived: Value(true)),
    );
    await pump(tester, session);

    // Bench Press, Push Up, Plank and the archived Old Row.
    expect(find.byType(StatusBadge), findsNWidgets(4));
    expect(
      find.descendant(
        of: find.widgetWithText(StatBlock, 'PRs'),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('bodyweight and timed PRs count and get badges', (tester) async {
    // Regression (#32): only weight counted, so a longest hold or most reps
    // never showed as a PR after the workout.
    final pushUp = await addExercise('Push Up', 'bodyweight_reps');
    final plank = await addExercise('Plank', 'timed');
    Future<int> session(DateTime date) => db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(date: date, workoutName: 'Core'),
    );
    Future<void> set(
      int sessionId,
      int exerciseId,
      int n, {
      int reps = 0,
      int? seconds,
    }) => db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: exerciseId,
        setNumber: n,
        weightKg: 0,
        reps: reps,
        durationSeconds: Value(seconds),
      ),
    );
    final earlier = await session(DateTime(2026, 11, 20, 18));
    await set(earlier, pushUp, 1, reps: 12);
    await set(earlier, plank, 1, seconds: 90);
    final latest = await session(DateTime(2026, 12, 1, 18));
    await set(latest, pushUp, 1, reps: 20); // new most reps
    await set(latest, pushUp, 2, reps: 14);
    await set(latest, plank, 1, seconds: 60); // short of the 90 s record

    final sessions = await db.sessionsDao.getAllSessions();
    final stats = await db.setsDao.getAllSessionStats();
    expect(stats[earlier]!.prCount, 1); // the 90 s plank
    expect(stats[latest]!.prCount, 1); // the 20 push-ups

    await pump(tester, sessions.firstWhere((s) => s.id == latest));
    expect(find.byType(StatusBadge), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(StatusBadge),
        matching: find.ancestor(
          of: find.textContaining('20 reps'),
          matching: find.byType(Row),
        ),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(StatBlock, 'PRs'),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('long-press shows Edit and Delete; a bodyweight set saves', (
    tester,
  ) async {
    final session = await seed();
    await pump(tester, session);

    await tester.longPress(find.textContaining('15 reps'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SecondaryButton, 'Edit'), findsOneWidget);
    expect(find.widgetWithText(SecondaryButton, 'Delete'), findsOneWidget);

    await tester.tap(find.widgetWithText(SecondaryButton, 'Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit set 1'), findsOneWidget);
    // No weight field for a bodyweight exercise.
    expect(find.text('Weight'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ValueField),
        matching: find.text('15 reps'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    final save = find.widgetWithText(PrimaryButton, 'Save');
    expect(tester.widget<PrimaryButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final pushUpSet = (await db.setsDao.getSetsForSession(
      session.id,
    )).firstWhere((s) => s.weightKg == 0 && s.durationSeconds == null);
    expect(pushUpSet.reps, 16);
    expect(find.textContaining('16 reps'), findsOneWidget);
    await unmount(tester);
  });
}
