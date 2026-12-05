import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/history/session_history_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// History listed only workout sessions: challenge attempts never showed up.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<({int challengeId, int bestAttemptId})> seed() async {
    final squat = await db
        .into(db.exercises)
        .insert(ExercisesCompanion.insert(name: 'Back Squat'));
    await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 12, 2, 18),
        workoutName: 'Leg Day',
      ),
    );
    final challengeId = await db.challengesDao.insertChallenge(
      ChallengesCompanion.insert(
        exerciseId: squat,
        targetWeightKg: const Value(140),
        targetReps: const Value(1),
      ),
    );
    final best = await db.challengesDao.insertAttempt(
      ChallengeAttemptsCompanion.insert(
        challengeId: challengeId,
        weightKg: const Value(130),
        reps: const Value(1),
        date: Value(DateTime(2026, 12, 4, 19)),
      ),
    );
    await db.challengesDao.insertAttempt(
      ChallengeAttemptsCompanion.insert(
        challengeId: challengeId,
        weightKg: const Value(120),
        reps: const Value(1),
        date: Value(DateTime(2026, 11, 20, 19)),
      ),
    );
    return (challengeId: challengeId, bestAttemptId: best);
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

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('attempts appear with sessions, newest first, by month', (
    tester,
  ) async {
    await seed();
    await pump(tester);

    final newAttempt = find.text('Challenge · 130 kg × 1 · target 140 kg');
    final oldAttempt = find.text('Challenge · 120 kg × 1 · target 140 kg');
    expect(newAttempt, findsOneWidget);
    expect(oldAttempt, findsOneWidget);
    expect(find.text('Back Squat'), findsNWidgets(2));
    expect(find.text('Leg Day'), findsOneWidget);
    expect(find.text('DECEMBER 2026'), findsOneWidget);
    expect(find.text('NOVEMBER 2026'), findsOneWidget);

    // Dec 4 attempt above the Dec 2 session above the Nov 20 attempt.
    final yNew = tester.getTopLeft(newAttempt).dy;
    final ySession = tester.getTopLeft(find.text('Leg Day')).dy;
    final yOld = tester.getTopLeft(oldAttempt).dy;
    expect(yNew, lessThan(ySession));
    expect(ySession, lessThan(yOld));

    // Only the challenge's best attempt carries the badge.
    expect(find.text('Best'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a met target reads "target met"', (tester) async {
    final s = await seed();
    await db.challengesDao.insertAttempt(
      ChallengeAttemptsCompanion.insert(
        challengeId: s.challengeId,
        weightKg: const Value(140),
        reps: const Value(1),
        date: Value(DateTime(2026, 12, 5, 9)),
      ),
    );
    await pump(tester);

    expect(find.text('Challenge · 140 kg × 1 · target met'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('swiping an attempt asks first, then deletes only it', (
    tester,
  ) async {
    final s = await seed();
    await pump(tester);

    await tester.drag(
      find.text('Challenge · 130 kg × 1 · target 140 kg'),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete attempt?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    final left = await db.challengesDao.getAttemptsForChallenge(s.challengeId);
    expect(left.map((a) => a.id), isNot(contains(s.bestAttemptId)));
    expect(left, hasLength(1));
    expect(await db.sessionsDao.getAllSessions(), hasLength(1));
    await unmount(tester);
  });

  testWidgets('with only attempts logged, History is not empty', (
    tester,
  ) async {
    await seed();
    await db.sessionsDao.deleteSession(
      (await db.sessionsDao.getAllSessions()).single.id,
    );
    await pump(tester);

    expect(find.text('Nothing logged yet'), findsNothing);
    expect(find.text('Back Squat'), findsNWidgets(2));
    await unmount(tester);
  });
}
