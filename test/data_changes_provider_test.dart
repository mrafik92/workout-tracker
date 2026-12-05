import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/challenges_providers.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/home_providers.dart';
import 'package:workout_tracker/providers/session_providers.dart';

/// #43: derived providers refresh after a DAO write on their own, with no
/// `ref.invalidate` from the screen that wrote.
void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Keeps [provider] alive and returns its value once it has settled.
  Future<T> settled<T>(ProviderListenable<AsyncValue<T>> provider) async {
    container.listen(provider, (_, _) {});
    for (var i = 0; i < 50; i++) {
      await pumpEventQueue();
      final value = container.read(provider);
      if (value.hasValue && !value.isLoading) return value.requireValue;
    }
    fail('$provider never settled');
  }

  Future<int> exercise(String name) => db.exercisesDao.insertExercise(
        ExercisesCompanion.insert(name: name),
      );

  Future<int> logSession(int exerciseId, double weightKg) =>
      db.sessionsDao.saveCompletedSession(
        WorkoutSessionsCompanion.insert(
          date: DateTime.now(),
          workoutName: 'Lower A',
        ),
        (sessionId) => [
          WorkoutSetsCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            setNumber: 1,
            reps: 5,
            weightKg: weightKg,
          ),
        ],
      );

  test('points score counts a newly saved workout', () async {
    expect(await settled(pointsScoreProvider), 0);

    await logSession(await exercise('Back Squat'), 100);

    expect(await settled(pointsScoreProvider), 5);
  });

  test('a refresh keeps the last value instead of flashing loading', () async {
    final squat = await exercise('Back Squat');
    await logSession(squat, 100);
    expect(await settled(pointsScoreProvider), 5);

    final states = <AsyncValue<int>>[];
    container.listen(pointsScoreProvider, (_, next) => states.add(next));
    await logSession(squat, 105);
    await settled(pointsScoreProvider);

    expect(states.where((s) => s.isLoading), isNotEmpty);
    for (final s in states.where((s) => s.isLoading)) {
      expect(s.hasValue, isTrue, reason: 'loading state dropped the value');
      expect(s.isRefreshing, isTrue);
    }
    expect(states.last.requireValue, 10);
  });

  test('personal records pick up a heavier set', () async {
    final squat = await exercise('Back Squat');
    await logSession(squat, 100);
    final before = await settled(personalRecordsProvider);
    expect(before.single.maxWeightKg, 100);

    await logSession(squat, 110);

    final after = await settled(personalRecordsProvider);
    expect(after.single.maxWeightKg, 110);
  });

  test('a challenge picks up a new attempt', () async {
    // The challenges query only watches `challenges`; attempts are joined in
    // per emission, so this relied on manual invalidation before.
    final pullUp = await exercise('Pull-up');
    final challengeId = await db.challengesDao.insertChallenge(
      ChallengesCompanion.insert(exerciseId: pullUp),
    );
    final before = await settled(activeChallengesProvider);
    expect(before.single.attempts, isEmpty);

    await db.challengesDao.insertAttempt(
      ChallengeAttemptsCompanion.insert(challengeId: challengeId),
    );

    final after = await settled(activeChallengesProvider);
    expect(after.single.attempts, hasLength(1));
  });
}
