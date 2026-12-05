import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/models/weight_goal_plan.dart';
import 'package:workout_tracker/utils/fasting_calculations.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';

/// Fasting in the weight-goal coach (fasting spec §5.1 to §5.3, ticket F3).
/// The pre-fasting behaviour is covered, unchanged, by
/// `weight_goal_calculations_test.dart`.

BodyweightEntry _entry(
  int id,
  DateTime date,
  double kg, {
  bool? fastedOverride,
}) => BodyweightEntry(
  id: id,
  date: date,
  weightKg: kg,
  fastedOverride: fastedOverride,
  syncId: 'bw-$id',
  updatedAt: date.toUtc(),
);

WeightGoalPlan _plan({
  required DateTime start,
  required double startWeightKg,
  required double targetWeightKg,
  required int durationWeeks,
  String goal = 'lose',
}) => WeightGoalPlan(
  goalDirection: goal,
  startDate: start,
  startWeightKg: startWeightKg,
  targetWeightKg: targetWeightKg,
  targetDate: DateTime(start.year, start.month, start.day + durationWeeks * 7),
  weighInIntervalDays: 7,
  remindersEnabled: true,
  gender: 'female',
  age: 30,
  heightCm: 170,
  activityLevel: 'moderate',
);

FastSpan _fast(int id, DateTime start, DateTime end) => FastSpan(
  id: id,
  startedAt: start,
  endedAt: end,
  targetMinutes: end.difference(start).inMinutes.clamp(60, 4320),
  protocol: FastingProtocol.custom,
);

/// Mon + Thu at 500 kcal.
FastingSchedule _fiveTwo({
  FastingCalorieMode mode = FastingCalorieMode.rebank,
  DateTime? since,
}) => FastingSchedule(
  fastDaysMask: 0x09,
  fastDayType: FastDayType.modified,
  fastDayKcal: 500,
  calorieMode: mode,
  since: since,
);

DateTime _d(DateTime start, int days, [int hour = 7]) =>
    DateTime(start.year, start.month, start.day + days, hour);

void main() {
  // A Monday, so plan weeks and calendar weeks line up.
  final start = DateTime(2026, 1, 5);

  group('without fasting data', () {
    test('an empty FastingContext changes nothing the coach says', () {
      final plan = _plan(
        start: start,
        startWeightKg: 80,
        targetWeightKg: 72,
        durationWeeks: 16,
      );
      final weighIns = [
        _entry(1, _d(start, 14), 79.0),
        _entry(2, _d(start, 28), 79.6),
      ];
      final now = _d(start, 28, 9);
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
      );
      final empty = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: const FastingContext(),
      );
      expect(empty.verdict, plain.verdict);
      expect(empty.message, plain.message);
      expect(empty.suggestedKcalDelta, plain.suggestedKcalDelta);
      expect(empty.dailyCalories, plain.dailyCalories);
      expect(empty.expectedWeightTodayKg, plain.expectedWeightTodayKg);
      expect(empty.weekTargets, isNull);
      expect(empty.projectedGoalDate, isNull);
      expect(empty.chartPoints.any((p) => p.fasted), isFalse);
    });
  });

  group('§1 regression: a 24 h fast no longer reads as ahead of pace', () {
    // 0.2 kg/wk plan. Two normal weigh-ins on pace, then one after a 24 h
    // fast, 1.5 kg lighter (water and glycogen).
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 76,
      durationWeeks: 20,
    );
    final weighIns = [
      _entry(1, _d(start, 14), 79.6),
      _entry(2, _d(start, 21), 79.4),
      _entry(3, _d(start, 28), 77.9),
    ];
    final fasting = FastingContext(
      schedule: const FastingSchedule(protocol: FastingProtocol.sixteenEight),
      spans: [_fast(1, _d(start, 27), _d(start, 28))], // 24 h, ends at 07:00
    );
    final now = _d(start, 28, 9);

    test(
      'without fasting the coach calls it ahead and suggests eating more',
      () {
        final before = WeightGoalCalculations.evaluate(
          plan: plan,
          weighIns: weighIns,
          now: now,
        );
        expect(before.verdict, WeightGoalVerdict.ahead);
        expect(before.suggestedKcalDelta, 100);
      },
    );

    test('with fasting the fasted weigh-in leaves the trend: on track', () {
      final after = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: fasting,
      );
      expect(after.verdict, WeightGoalVerdict.onTrack);
      expect(after.suggestedKcalDelta, isNull);
      expect(
        after.message,
        startsWith(
          'Your last weigh-in came after a 24 h fast, so the trend leaves '
          'it out.',
        ),
      );
      expect(after.trendWeightKg, closeTo((79.6 + 79.4) / 2, 1e-9));
      expect(after.lastWeighInFastedHours, closeTo(24, 1e-9));
      expect(after.lastWeighInCheck?.reason, FastedWeighInReason.timedFast);

      // It still shows on the chart, as a fasted (hollow) point.
      final last = after.chartPoints.lastWhere((p) => p.actualKg != null);
      expect(last.actualKg, 77.9);
      expect(last.fasted, isTrue);
      expect(
        after.chartPoints.where((p) => p.actualKg != null && p.fasted),
        hasLength(1),
      );
    });

    test('a normal 16:8 morning weigh-in stays in the trend', () {
      final sixteen = FastingContext(
        schedule: const FastingSchedule(protocol: FastingProtocol.sixteenEight),
        spans: [_fast(1, _d(start, 27, 15), _d(start, 28))], // 16 h
      );
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
      );
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: sixteen,
      );
      expect(result.trendWeightKg, plain.trendWeightKg);
      expect(result.verdict, plain.verdict);
      expect(result.lastWeighInCheck?.fasted, isFalse);
      expect(result.lastWeighInFastedHours, isNull);
    });
  });

  group('provisional fallback (§5.2)', () {
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 72,
      durationWeeks: 16,
    );
    // Normal at day 14, then two fasted readings 9 days later: nothing
    // normal is left in the last window.
    final weighIns = [
      _entry(1, _d(start, 14), 79.0),
      _entry(2, _d(start, 23), 77.2),
      _entry(3, _d(start, 25), 76.8),
    ];
    final fasting = FastingContext(
      spans: [
        _fast(1, _d(start, 22), _d(start, 23)), // 24 h
        _fast(2, _d(start, 24, 9), _d(start, 25)), // 22 h
      ],
    );
    final now = _d(start, 25, 9);

    test('without fasting the light readings confirm a calorie change', () {
      final before = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
      );
      expect(before.suggestedKcalDelta, isNotNull);
      expect(before.isConfirmed, isTrue);
    });

    test('every reading in the window fasted: used, but provisional', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: fasting,
      );
      expect(result.isProvisional, isTrue);
      expect(result.isConfirmed, isFalse);
      expect(result.suggestedKcalDelta, isNull);
      expect(result.trendWeightKg, closeTo((77.2 + 76.8) / 2, 1e-9));
      expect(
        result.message,
        'Your last weigh-in came after a 22 h fast. Every weigh-in this week '
        'was fasted, so this check-in is provisional: no calorie change '
        'until you log one after a normal day.',
      );
    });

    test('a fasted-only check-in never counts toward confirmation', () {
      // A normal reading after the fasted-only check-ins, too fast in the
      // same direction as the fasted-only one before it. Without fasting
      // the two confirm each other; with it, the fasted-only check-in does
      // not count.
      final more = [...weighIns, _entry(4, _d(start, 33), 76.0)];
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: more,
        now: _d(start, 33, 9),
      );
      expect(plain.verdict, WeightGoalVerdict.tooFast);
      expect(plain.isConfirmed, isTrue);

      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: more,
        now: _d(start, 33, 9),
        fasting: fasting,
      );
      expect(result.verdict, WeightGoalVerdict.tooFast);
      expect(result.isProvisional, isFalse);
      expect(result.isConfirmed, isFalse);
      expect(result.suggestedKcalDelta, 100);
    });
  });

  group('fastedOverride (§5.2)', () {
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 76,
      durationWeeks: 20,
    );
    final now = _d(start, 28, 9);

    test('true leaves a weigh-in out with no fasting data at all', () {
      final weighIns = [
        _entry(1, _d(start, 14), 79.6),
        _entry(2, _d(start, 21), 79.4),
        _entry(3, _d(start, 28), 77.9, fastedOverride: true),
      ];
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: const FastingContext(),
      );
      expect(result.verdict, WeightGoalVerdict.onTrack);
      expect(
        result.message,
        startsWith(
          'You marked your last weigh-in as fasted, so the trend leaves it '
          'out.',
        ),
      );
      expect(result.lastWeighInCheck?.overridden, isTrue);
      expect(
        result.chartPoints.lastWhere((p) => p.actualKg != null).fasted,
        isTrue,
      );
    });

    test('false keeps a weigh-in the rule would leave out', () {
      final weighIns = [
        _entry(1, _d(start, 14), 79.6),
        _entry(2, _d(start, 21), 79.4),
        _entry(3, _d(start, 28), 77.9, fastedOverride: false),
      ];
      final fasting = FastingContext(
        spans: [_fast(1, _d(start, 27), _d(start, 28))], // 24 h
      );
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
      );
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: fasting,
      );
      expect(result.trendWeightKg, plain.trendWeightKg);
      expect(result.verdict, WeightGoalVerdict.ahead);
      expect(result.message, plain.message);
      expect(result.lastWeighInCheck?.fasted, isFalse);
      expect(result.lastWeighInCheck?.overridden, isTrue);
      expect(result.chartPoints.any((p) => p.fasted), isFalse);
    });
  });

  group('calories and macros (§5.1)', () {
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 76,
      durationWeeks: 8,
    );
    final t = WeightGoalCalculations.dailyCaloriesFor(
      plan,
      weightKgForCalc: 80,
    );
    final base = WeightGoalCalculations.macrosFor(plan, weightKgForCalc: 80);

    test('macrosFor takes a calorie override and keeps protein', () {
      final m = WeightGoalCalculations.macrosFor(
        plan,
        weightKgForCalc: 80,
        caloriesOverride: 2600,
      );
      expect(m.dailyCalories, 2600);
      expect(m.proteinG, base.proteinG);
      expect(m.fatG, greaterThan(base.fatG));
      expect(m.carbsG, greaterThan(base.carbsG));
      expect(m.proteinG * 4 + m.fatG * 9 + m.carbsG * 4, closeTo(2600, 1));
    });

    test('rebank: fast days at 500, eating days share the rest', () {
      // Wednesday of the first week. Worked example: T = 2000 gives 2,600.
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: _d(start, 2, 9),
        fasting: FastingContext(schedule: _fiveTwo()),
      );
      final week = result.weekTargets!;
      expect(week, hasLength(7));
      final eating = (7 * t - 1000) / 5;
      expect(eating, lessThan(t * kRebankEatingCapFactor));
      for (final d in week) {
        if (d.day.weekday == DateTime.monday ||
            d.day.weekday == DateTime.thursday) {
          expect(d.kcal, 500);
          expect(d.isFastDay, isTrue);
        } else {
          expect(d.kcal, closeTo(eating, 1e-6));
        }
      }
      expect(week.fold<double>(0, (s, d) => s + d.kcal), closeTo(7 * t, 1e-6));
      expect(result.todayTarget!.day, DateTime(2026, 1, 7));
      expect(result.dailyCalories, closeTo(eating, 1e-6));
      expect(result.proteinG, closeTo(base.proteinG, 1e-9));
      expect(result.effectiveWeeklyRateKg, plan.requiredWeeklyRateKg);
      expect(result.projectedGoalDate, isNull);
    });

    test('rebank: on a fast day today is the fast day target', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: _d(start, 3, 9), // Thursday
        fasting: FastingContext(schedule: _fiveTwo()),
      );
      expect(result.dailyCalories, 500);
      expect(result.todayTarget!.fastDayType, FastDayType.modified);
      expect(result.proteinG, lessThanOrEqualTo(0.6 * 500 / 4 + 1e-9));
    });

    test('extra: 0.5 kg/wk plus two 500 kcal days is a warn pace', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: _d(start, 2, 9),
        fasting: FastingContext(
          schedule: _fiveTwo(mode: FastingCalorieMode.extra),
        ),
      );
      expect(plan.requiredWeeklyRateKg, closeTo(0.5, 1e-9));
      final effective = 0.5 + 2 * (t - 500) / 7700;
      expect(result.effectiveWeeklyRateKg, closeTo(effective, 1e-9));
      // With T = 2000 this is the spec's 0.89 kg/wk.
      expect(0.5 + 2 * (2000 - 500) / 7700, closeTo(0.89, 0.005));
      expect(
        WeightGoalCalculations.paceWarningFor(
          'lose',
          result.effectiveWeeklyRateKg!,
        ),
        'warn',
      );
      // Eating days stay at T.
      expect(result.dailyCalories, closeTo(t, 1e-9));
      expect(
        result.weekTargets!.where((d) => !d.isFastDay).map((d) => d.kcal),
        everyElement(closeTo(t, 1e-9)),
      );
    });

    test('extra is for lose plans only: a build plan re-banks', () {
      final build = _plan(
        start: start,
        startWeightKg: 70,
        targetWeightKg: 72,
        durationWeeks: 16,
        goal: 'build',
      );
      final result = WeightGoalCalculations.evaluate(
        plan: build,
        weighIns: const [],
        now: _d(start, 2, 9),
        fasting: FastingContext(
          schedule: _fiveTwo(mode: FastingCalorieMode.extra),
        ),
      );
      final bt = WeightGoalCalculations.dailyCaloriesFor(
        build,
        weightKgForCalc: 70,
      );
      expect(result.effectiveWeeklyRateKg, build.requiredWeeklyRateKg);
      expect(result.projectedGoalDate, isNull);
      expect(result.dailyCalories, greaterThan(bt));
      expect(
        result.weekTargets!.fold<double>(0, (s, d) => s + d.kcal),
        closeTo(7 * bt, 1e-6),
      );
    });
  });

  group('expected weight and projection (§5.3)', () {
    // 80 → 76 in 8 weeks: 0.5 kg/wk. Extra mode from week 3 (Mon 19 Jan).
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 76,
      durationWeeks: 8,
    );
    final since = DateTime(2026, 1, 19, 10);
    final t = WeightGoalCalculations.dailyCaloriesFor(
      plan,
      weightKgForCalc: 80,
    );
    final weekKg = 2 * (t - 500) / 7700;
    FastingContext ctx({List<FastDayLog> days = const []}) => FastingContext(
      schedule: _fiveTwo(mode: FastingCalorieMode.extra, since: since),
      days: days,
    );
    WeightGoalProgress at(DateTime now, {List<FastDayLog> days = const []}) =>
        WeightGoalCalculations.evaluate(
          plan: plan,
          weighIns: const [],
          now: now,
          fasting: ctx(days: days),
        );

    test('base rate up to the schedule anchor', () {
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: DateTime(2026, 1, 19),
      );
      expect(
        at(DateTime(2026, 1, 12)).expectedWeightTodayKg,
        closeTo(79.5, 1e-9),
      );
      expect(
        at(DateTime(2026, 1, 19)).expectedWeightTodayKg,
        closeTo(plain.expectedWeightTodayKg!, 1e-9),
      );
    });

    test('effective rate after it', () {
      // One full week of extra mode: base 1.5 kg plus the two fast days.
      expect(
        at(DateTime(2026, 1, 26)).expectedWeightTodayKg,
        closeTo(80 - 1.5 - weekKg, 1e-9),
      );
    });

    test('logged weeks: a broken fast day adds no extra deficit', () {
      final broken = FastDayLog(
        id: 1,
        day: DateTime(2026, 1, 19),
        type: FastDayType.modified,
        kcalTarget: 500,
        status: FastDayStatus.broken,
      );
      expect(
        at(DateTime(2026, 1, 26), days: [broken]).expectedWeightTodayKg,
        closeTo(80 - 1.5 - weekKg / 2, 1e-9),
      );
    });

    test('stops at the target weight; projected goal date before target', () {
      final result = at(DateTime(2026, 1, 12));
      final goal = result.projectedGoalDate!;
      expect(goal.isBefore(plan.targetDate), isTrue);
      expect(goal.isAfter(since), isTrue);
      // The plan's own target date never moves (FR-025).
      expect(plan.targetDate, DateTime(2026, 3, 2));

      expect(at(goal).expectedWeightTodayKg, closeTo(76, 1e-9));
      final dayBefore = DateTime(goal.year, goal.month, goal.day - 1);
      expect(at(dayBefore).expectedWeightTodayKg, greaterThan(76));
      expect(at(plan.targetDate).expectedWeightTodayKg, closeTo(76, 1e-9));
      final later = DateTime(goal.year, goal.month, goal.day + 5);
      expect(at(later).expectedWeightTodayKg, closeTo(76, 1e-9));

      // The chart keeps the bends: anchor and goal date, then target.
      final points = result.chartPoints;
      expect(points.map((p) => p.date), [
        plan.startDate,
        DateTime(2026, 1, 19),
        goal,
        plan.targetDate,
      ]);
      expect(points.last.projectedKg, closeTo(76, 1e-9));
      expect(points[1].actualKg, isNull);
    });

    test('rebank leaves the projected line alone', () {
      final rebank = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: DateTime(2026, 1, 26),
        fasting: FastingContext(schedule: _fiveTwo(since: since)),
      );
      final plain = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: DateTime(2026, 1, 26),
      );
      expect(rebank.expectedWeightTodayKg, plain.expectedWeightTodayKg);
      expect(
        rebank.chartPoints.map((p) => p.projectedKg),
        plain.chartPoints.map((p) => p.projectedKg),
      );
    });
  });

  group('verdict against the effective rate (§5.3)', () {
    // Planned 0.5 kg/wk, extra fast days Mon + Thu from the start; losing
    // about 0.84 kg/wk. Weigh-ins on Wednesdays, clear of the fast days.
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 72,
      durationWeeks: 16,
    );
    final weighIns = [
      _entry(1, _d(start, 16, 0), 80 - 0.84 * 16 / 7),
      _entry(2, _d(start, 30, 0), 80 - 0.84 * 30 / 7),
    ];
    final now = _d(start, 30, 9);

    test('without fasting it is too fast', () {
      final before = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
      );
      expect(before.verdict, WeightGoalVerdict.tooFast);
    });

    test('with extra fast days it is on track', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: weighIns,
        now: now,
        fasting: FastingContext(
          schedule: _fiveTwo(mode: FastingCalorieMode.extra),
        ),
      );
      expect(result.verdict, WeightGoalVerdict.onTrack);
      expect(result.plannedRateKgPerWeek, closeTo(0.84, 0.03));
      expect(result.toleranceKgPerWeek, 0.25);
      expect(result.lastWeighInCheck?.fasted, isFalse);
    });
  });

  group('chart fast-day markers', () {
    final plan = _plan(
      start: start,
      startWeightKg: 80,
      targetWeightKg: 76,
      durationWeeks: 8,
    );

    test('fasted fast days from plan start to today', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: const [],
        now: DateTime(2026, 1, 15, 9),
        fasting: FastingContext(
          schedule: _fiveTwo(),
          days: [
            FastDayLog(
              id: 1,
              day: DateTime(2026, 1, 8),
              type: FastDayType.modified,
              kcalTarget: 500,
              status: FastDayStatus.broken,
            ),
            FastDayLog(
              id: 2,
              day: DateTime(2026, 1, 10),
              type: FastDayType.water,
              kcalTarget: 0,
              status: FastDayStatus.done,
            ),
          ],
        ),
      );
      expect(result.fastDayMarkers.map((m) => m.day), [
        DateTime(2026, 1, 5),
        DateTime(2026, 1, 10),
        DateTime(2026, 1, 12),
        DateTime(2026, 1, 15),
      ]);
      expect(result.fastDayMarkers[1].type, FastDayType.water);
    });

    test('a weigh-in on a fast day is fasted on the chart', () {
      final result = WeightGoalCalculations.evaluate(
        plan: plan,
        weighIns: [
          _entry(1, _d(start, 2), 79.8), // Wed
          _entry(2, _d(start, 3, 20), 79.0), // Thu, a fast day
        ],
        now: _d(start, 3, 21),
        fasting: FastingContext(schedule: _fiveTwo()),
      );
      final actual = result.chartPoints.where((p) => p.actualKg != null);
      expect(actual.map((p) => p.fasted), [false, false, true]);
      expect(
        result.message,
        startsWith(
          'Your last weigh-in was on a fast day, so the trend '
          'leaves it out.',
        ),
      );
      expect(result.lastWeighInCheck?.reason, FastedWeighInReason.fastDay);
      expect(result.lastWeighInFastedHours, isNull);
    });
  });
}
