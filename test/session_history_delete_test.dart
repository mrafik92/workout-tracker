import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/history/session_history_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// Regression for #22: swiping a session in History deleted it and all its
/// sets at once, with no confirmation.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<int> seed() async {
    final bench = await db
        .into(db.exercises)
        .insert(ExercisesCompanion.insert(name: 'Bench Press'));
    final sessionId = await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 12, 1, 18),
        workoutName: 'Push Day',
      ),
    );
    await db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: bench,
        setNumber: 1,
        weightKg: 80,
        reps: 8,
      ),
    );
    return sessionId;
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: const SessionHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester) async {
    await tester.drag(find.text('Push Day'), const Offset(-600, 0));
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('a swipe asks first; Cancel keeps the session', (tester) async {
    final sessionId = await seed();
    await pump(tester);

    await swipe(tester);
    expect(find.text('Delete session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Push Day'), findsOneWidget);
    expect(await db.sessionsDao.getAllSessions(), hasLength(1));
    expect(await db.setsDao.getSetsForSession(sessionId), hasLength(1));
    await unmount(tester);
  });

  testWidgets('a swipe then Delete removes the session and its sets', (
    tester,
  ) async {
    final sessionId = await seed();
    await pump(tester);

    await swipe(tester);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(await db.sessionsDao.getAllSessions(), isEmpty);
    expect(await db.setsDao.getSetsForSession(sessionId), isEmpty);
    await unmount(tester);
  });
}
