import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/models/weight_goal_plan.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/home_providers.dart';
import 'package:workout_tracker/providers/weight_goal_providers.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';

/// The weight-goal providers and the fasting flag (fasting spec §8): with
/// the flag off the coach gets no `FastingContext` and its output is the
/// same as with no fasting data at all.

/// Every field of [p] that existed before fasting, plus the fasting ones,
/// in a form `expect` can compare.
List<Object?> _digest(WeightGoalProgress p) => [
  p.verdict,
  p.message,
  p.isProvisional,
  p.isConfirmed,
  p.suggestedKcalDelta,
  p.trendWeightKg,
  p.expectedWeightTodayKg,
  p.actualRateKgPerWeek,
  p.plannedRateKgPerWeek,
  p.toleranceKgPerWeek,
  p.dailyCalories,
  p.proteinG,
  p.fatG,
  p.carbsG,
  p.weeksRemaining,
  p.progressFraction,
  [
    for (final c in p.chartPoints)
      [c.date, c.actualKg, c.projectedKg, c.fasted],
  ],
  p.weekTargets,
  p.todayTarget,
  p.effectiveWeeklyRateKg,
  p.projectedGoalDate,
  p.lastWeighInCheck,
  p.lastWeighInFastedHours,
  p.fastDayMarkers,
];

void main() {
  late AppDatabase db;

  final now = DateTime.now();
  DateTime daysAgo(int n, [int hour = 7]) =>
      DateTime(now.year, now.month, now.day - n, hour);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedPlan() async {
    await db.userProfileDao.upsertProfile(
      UserProfilesCompanion(
        name: const Value(''),
        gender: const Value('female'),
        age: const Value(30),
        heightCm: const Value(170),
        weightKg: const Value(80),
        targetWeightKg: const Value(76),
        fitnessGoal: const Value('lose'),
        activityLevel: const Value('moderate'),
        weeklyRateKg: const Value(0.2),
        planStartDate: Value(daysAgo(28, 0)),
        planStartWeightKg: const Value(80),
        planTargetDate: Value(daysAgo(28, 0).add(const Duration(days: 140))),
        weighInIntervalDays: const Value(7),
        weighInRemindersEnabled: const Value(false),
      ),
    );
    for (final (back, kg) in [(14, 79.6), (7, 79.4), (0, 77.9)]) {
      await db.bodyweightDao.insertBodyweight(
        BodyweightEntriesCompanion(
          date: Value(daysAgo(back)),
          weightKg: Value(kg),
        ),
      );
    }
  }

  /// A 24 h fast ending at today's weigh-in, an every-day extra-deficit fast
  /// day schedule and a logged fast day: everything that could change the
  /// coach's output.
  Future<void> seedFasting() async {
    await db.userProfileDao.saveFastingSchedule(
      const FastingScheduleColumns(
        protocol: '16_8',
        fastDaysMask: 0x7f,
        fastDayType: 'modified',
        fastDayKcal: 500,
        calorieMode: 'extra',
      ),
      now: daysAgo(28, 0),
    );
    final id = await db.fastingDao.startFast(
      startedAt: daysAgo(1),
      targetMinutes: 24 * 60,
      protocol: '24h',
    );
    await db.fastingDao.endFast(id, daysAgo(0));
    await db.fastingDao.upsertFastingDay(
      day: daysAgo(3),
      type: 'water',
      kcalTarget: 0,
      status: 'done',
    );
  }

  Future<ProviderContainer> containerWith({required bool flagOn}) async {
    SharedPreferences.setMockInitialValues({
      AppFeature.fasting.prefsKey: flagOn,
    });
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await container.read(featureFlagsProvider.notifier).ready;
    container.listen(weightGoalProgressProvider, (_, _) {});
    container.listen(weightGoalHomeViewModelProvider, (_, _) {});
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container;
  }

  test('flag off: identical to no fasting data at all', () async {
    await seedPlan();
    final withoutData = await containerWith(flagOn: false);
    final baseline = withoutData.read(weightGoalProgressProvider);
    expect(baseline.verdict, isNot(WeightGoalVerdict.noPlan));

    await seedFasting();
    final flagOff = await containerWith(flagOn: false);
    expect(flagOff.read(weightGoalFastingContextProvider), isNull);
    final progress = flagOff.read(weightGoalProgressProvider);
    expect(_digest(progress), _digest(baseline));

    // And the same as calling the engine without fasting.
    final plan = WeightGoalPlan.fromProfile(
      await db.userProfileDao.getProfile(),
    );
    final weighIns = flagOff.read(allBodyweightsProvider).value!;
    expect(
      _digest(progress),
      _digest(WeightGoalCalculations.evaluate(plan: plan, weighIns: weighIns)),
    );

    final home = flagOff.read(weightGoalHomeViewModelProvider);
    expect(home.todayCalories, baseline.dailyCalories);
    expect(home.todayTarget, isNull);
    expect(home.statusMessage, baseline.message);
  });

  test('flag on: the coach takes the fasting data into account', () async {
    await seedPlan();
    await seedFasting();
    final container = await containerWith(flagOn: true);
    final context = container.read(weightGoalFastingContextProvider);
    expect(context, isNotNull);
    expect(context!.schedule, isNotNull);
    expect(context.spans, hasLength(1));
    expect(context.days, hasLength(1));

    final progress = container.read(weightGoalProgressProvider);
    expect(progress.lastWeighInCheck?.fasted, isTrue);
    // Every day is a fast day here, so every weigh-in is fasted: the
    // check-in is provisional.
    expect(
      progress.message,
      startsWith('Your last weigh-in came after a 24 h'),
    );
    expect(progress.isProvisional, isTrue);
    expect(progress.suggestedKcalDelta, isNull);
    expect(progress.effectiveWeeklyRateKg, greaterThan(0.2));
    expect(progress.projectedGoalDate, isNotNull);
    expect(progress.weekTargets, hasLength(7));
    expect(progress.dailyCalories, progress.todayTarget!.kcal);

    final home = container.read(weightGoalHomeViewModelProvider);
    expect(home.todayCalories, progress.todayTarget!.kcal);
    expect(home.todayTarget, isNotNull);
    expect(home.statusMessage, progress.message);
  });
}
