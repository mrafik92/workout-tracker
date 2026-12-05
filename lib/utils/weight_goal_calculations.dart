import 'dart:math';

import '../database/app_database.dart';
import '../models/fasting.dart';
import '../models/weight_goal_plan.dart';
import 'fasting_calculations.dart';
import 'profile_calculations.dart';

/// Coaching status for a weight goal plan, evaluated at the latest weigh-in
/// (or at "now" when no weigh-ins have been logged yet).
enum WeightGoalVerdict {
  /// No active plan exists.
  noPlan,

  /// Not enough weigh-in data since the plan started to compute a reliable
  /// trend (0 or 1 readings). Provisional — never confirms a calorie change.
  buildingTrend,

  /// Actual progress is within tolerance of the planned pace.
  onTrack,

  /// Progress is slower than planned (beyond tolerance).
  behind,

  /// Progress is faster than planned but still within a safe pace.
  ahead,

  /// Progress is faster than planned and the *actual* pace itself has
  /// entered the caution zone (warn-level pace).
  tooFast,

  /// Actual pace has entered the danger zone — a real safety concern.
  unsafe,

  /// Short-term trend has been flat (~<0.10 kg/wk) for two consecutive
  /// check-ins while pursuing a loss/build goal.
  plateau,

  /// Maintenance plan, trend within the maintenance band.
  maintenanceOnTrack,

  /// Trend weight is within the target band of the desired weight.
  goalReached,
}

/// Macro suggestion in grams, alongside the calorie target it was derived
/// from.
class MacroTargets {
  final double dailyCalories;
  final double proteinG;
  final double fatG;
  final double carbsG;

  const MacroTargets({
    required this.dailyCalories,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
  });
}

/// A single point on the trend/projection chart.
class WeightChartPoint {
  final DateTime date;
  final double? actualKg;
  final double projectedKg;

  /// The weigh-in counts as fasted (fasting spec §5.2), so the trend leaves
  /// it out. The chart draws it as a hollow point. Always false without a
  /// [FastingContext].
  final bool fasted;

  const WeightChartPoint({
    required this.date,
    required this.actualKg,
    required this.projectedKg,
    this.fasted = false,
  });
}

/// The fasting data the coach takes into account (fasting spec §5): the
/// schedule, the timed fasts and the logged fast days. Each weigh-in's own
/// `BodyweightEntry.fastedOverride` is read from the entry itself.
///
/// [WeightGoalCalculations.evaluate] without one behaves exactly as it did
/// before fasting existed; the providers pass none while the fasting flag is
/// off.
class FastingContext {
  final FastingSchedule? schedule;
  final List<FastSpan> spans;
  final List<FastDayLog> days;

  const FastingContext({
    this.schedule,
    this.spans = const [],
    this.days = const [],
  });

  /// Whether there is any fasting to account for: a schedule, a timed fast
  /// or a logged fast day. Without any, only a weigh-in's
  /// `fastedOverride == true` can change the result.
  bool get isActive =>
      (schedule?.isActive ?? false) || spans.isNotEmpty || days.isNotEmpty;

  FastingCalorieMode get calorieMode =>
      schedule?.calorieMode ?? FastingCalorieMode.rebank;

  /// The §5.2 rule for [entry], honouring its `fastedOverride`.
  FastedWeighInCheck checkWeighIn(BodyweightEntry entry) =>
      FastingCalculations.checkWeighIn(
        entry.date,
        spans,
        days,
        schedule,
        fastedOverride: entry.fastedOverride,
      );
}

/// Full coaching evaluation for the current state of a plan.
class WeightGoalProgress {
  final WeightGoalVerdict verdict;
  final String message;
  final bool isProvisional;

  /// True once a behind/ahead/tooFast direction has repeated for two
  /// consecutive check-ins (FR-022). Never true for the very first
  /// off-track check-in in a new direction.
  final bool isConfirmed;

  /// Suggested daily calorie delta (kcal/day) implied by the current
  /// status. Null when no adjustment is suggested (on track / provisional /
  /// no plan). This is guidance only — the app never auto-applies it
  /// (FR-025).
  final int? suggestedKcalDelta;

  final double? trendWeightKg;
  final double? expectedWeightTodayKg;
  final double? actualRateKgPerWeek;
  final double? plannedRateKgPerWeek;
  final double? toleranceKgPerWeek;

  final double? dailyCalories;
  final double? proteinG;
  final double? fatG;
  final double? carbsG;

  final double? weeksRemaining;

  /// 0.0–1.0 fraction of the plan's weight distance covered so far, for a
  /// progress bar. Clamped; null when there's no meaningful start→target
  /// distance (maintenance plans).
  final double? progressFraction;

  final List<WeightChartPoint> chartPoints;

  // ── Fasting (fasting spec §5); all null/empty without a FastingContext ──

  /// The seven days of this plan week (Mon to Sun) with their kcal and
  /// macros (§5.1). [dailyCalories] and the macros above are today's.
  final List<DayTarget>? weekTargets;

  /// Today's entry of [weekTargets].
  final DayTarget? todayTarget;

  /// The planned pace including fast days (§5.3): the plan's rate in
  /// `rebank` mode, plus the fast days' extra deficit in `extra` mode.
  final double? effectiveWeeklyRateKg;

  /// When the expected-weight line reaches the target at the effective pace
  /// ("At this pace: 14 Mar"). Only in `extra` mode on a `lose` plan. The
  /// plan's own target date never moves (FR-025).
  final DateTime? projectedGoalDate;

  /// The §5.2 check of the latest weigh-in since the plan started.
  final FastedWeighInCheck? lastWeighInCheck;

  /// Length in hours of the timed fast behind the latest weigh-in, when a
  /// timed fast made it fasted ("Fasted 22 h").
  final double? lastWeighInFastedHours;

  /// Fast days (fasted, from plan start to today) for the chart's x-axis
  /// ticks.
  final List<ResolvedFastDay> fastDayMarkers;

  const WeightGoalProgress({
    required this.verdict,
    required this.message,
    this.isProvisional = false,
    this.isConfirmed = false,
    this.suggestedKcalDelta,
    this.trendWeightKg,
    this.expectedWeightTodayKg,
    this.actualRateKgPerWeek,
    this.plannedRateKgPerWeek,
    this.toleranceKgPerWeek,
    this.dailyCalories,
    this.proteinG,
    this.fatG,
    this.carbsG,
    this.weeksRemaining,
    this.progressFraction,
    this.chartPoints = const [],
    this.weekTargets,
    this.todayTarget,
    this.effectiveWeeklyRateKg,
    this.projectedGoalDate,
    this.lastWeighInCheck,
    this.lastWeighInFastedHours,
    this.fastDayMarkers = const [],
  });

  /// A copy with the given fields replaced.
  WeightGoalProgress copyWith({
    WeightGoalVerdict? verdict,
    String? message,
    bool? isProvisional,
    bool? isConfirmed,
    int? Function()? suggestedKcalDelta,
    double? dailyCalories,
    double? proteinG,
    double? fatG,
    double? carbsG,
    List<DayTarget>? weekTargets,
    DayTarget? todayTarget,
    double? effectiveWeeklyRateKg,
    DateTime? projectedGoalDate,
    FastedWeighInCheck? lastWeighInCheck,
    double? lastWeighInFastedHours,
    List<ResolvedFastDay>? fastDayMarkers,
  }) => WeightGoalProgress(
    verdict: verdict ?? this.verdict,
    message: message ?? this.message,
    isProvisional: isProvisional ?? this.isProvisional,
    isConfirmed: isConfirmed ?? this.isConfirmed,
    suggestedKcalDelta: suggestedKcalDelta == null
        ? this.suggestedKcalDelta
        : suggestedKcalDelta(),
    trendWeightKg: trendWeightKg,
    expectedWeightTodayKg: expectedWeightTodayKg,
    actualRateKgPerWeek: actualRateKgPerWeek,
    plannedRateKgPerWeek: plannedRateKgPerWeek,
    toleranceKgPerWeek: toleranceKgPerWeek,
    dailyCalories: dailyCalories ?? this.dailyCalories,
    proteinG: proteinG ?? this.proteinG,
    fatG: fatG ?? this.fatG,
    carbsG: carbsG ?? this.carbsG,
    weeksRemaining: weeksRemaining,
    progressFraction: progressFraction,
    chartPoints: chartPoints,
    weekTargets: weekTargets ?? this.weekTargets,
    todayTarget: todayTarget ?? this.todayTarget,
    effectiveWeeklyRateKg: effectiveWeeklyRateKg ?? this.effectiveWeeklyRateKg,
    projectedGoalDate: projectedGoalDate ?? this.projectedGoalDate,
    lastWeighInCheck: lastWeighInCheck ?? this.lastWeighInCheck,
    lastWeighInFastedHours:
        lastWeighInFastedHours ?? this.lastWeighInFastedHours,
    fastDayMarkers: fastDayMarkers ?? this.fastDayMarkers,
  );

  static const noPlan = WeightGoalProgress(
    verdict: WeightGoalVerdict.noPlan,
    message: 'Set a weight goal to get a personalized plan.',
  );
}

/// A single evaluated check-in used internally to detect two-consecutive
/// off-track streaks (FR-022) and plateaus (FR-023).
class _CheckIn {
  final DateTime date;
  final double trendWeightKg;
  final bool isProvisional;
  final double elapsedWeeks;

  /// Positive = progress in the intended direction (loss for `lose`, gain
  /// for `build`) since plan start, measured via the short-term trend.
  final double actualRateKgPerWeek;

  /// Positive = progress in the intended direction since the *previous*
  /// check-in (used for plateau detection).
  final double shortTermRateKgPerWeek;

  /// Every weigh-in in the window was fasted, so the trend had to use them
  /// (fasting spec §5.2). Provisional: never confirms a calorie change.
  final bool fastedOnly;

  const _CheckIn({
    required this.date,
    required this.trendWeightKg,
    required this.isProvisional,
    required this.elapsedWeeks,
    required this.actualRateKgPerWeek,
    required this.shortTermRateKgPerWeek,
    this.fastedOnly = false,
  });
}

/// The check-in replay plus what fasting did to the latest weigh-in.
class _Replay {
  final List<_CheckIn> checkIns;

  /// The §5.2 check of the latest weigh-in since plan start; null without a
  /// [FastingContext] or without weigh-ins.
  final FastedWeighInCheck? lastCheck;

  /// The latest weigh-in was fasted and the trend left it out (another
  /// weigh-in in its window was not fasted).
  final bool lastLeftOut;

  const _Replay(this.checkIns, {this.lastCheck, this.lastLeftOut = false});
}

/// Wraps [ProfileCalculations] to implement the Weight Goal Coaching Loop:
/// pace guardrails, on-track tolerance, plateau/maintenance/goal-reached
/// detection, and calorie/macro suggestions. Never mutates the plan itself
/// (FR-025) — everything here is a pure, side-effect-free read.
class WeightGoalCalculations {
  const WeightGoalCalculations._();

  static const _kMinWeeks = 1 / 7; // 1 day, avoids divide-by-zero

  // ── Pace guardrails (FR-009 / FR-010) ───────────────────────────────────

  /// null = safe, 'warn' = aggressive, 'danger' = not recommended.
  /// [rateKgPerWeek] is a positive magnitude.
  /// Two weekly rates closer than this are the same pace. Stored rates are
  /// derived from dates and weights, so the recommended 0.5 kg can come back
  /// as 0.5004; the pace options and the warnings both use this tolerance so
  /// that a rate never matches "Recommended" and draws a warning (#20).
  static const double paceToleranceKgPerWeek = 0.01;

  /// Whether [rateKgPerWeek] is the same pace as [optionKgPerWeek].
  static bool isSamePace(double rateKgPerWeek, double optionKgPerWeek) =>
      (rateKgPerWeek - optionKgPerWeek).abs() < paceToleranceKgPerWeek;

  /// null = safe, 'warn' = aggressive, 'danger' = not recommended. A rate
  /// within [paceToleranceKgPerWeek] of a threshold counts as that threshold.
  static String? paceWarningFor(String goalDirection, double rateKgPerWeek) {
    final (warnAbove, dangerFrom) = switch (goalDirection) {
      'lose' => (0.5, 1.0),
      'build' => (0.25, 0.75),
      _ => (null, null),
    };
    if (warnAbove == null || dangerFrom == null) return null;
    if (rateKgPerWeek > dangerFrom - paceToleranceKgPerWeek) return 'danger';
    if (rateKgPerWeek >= warnAbove + paceToleranceKgPerWeek) return 'warn';
    return null;
  }

  // ── Tolerance band (FR-018) ──────────────────────────────────────────────

  static double toleranceKgPerWeek(double plannedRateKgPerWeek) =>
      max(0.10, min(0.25, plannedRateKgPerWeek * 0.50));

  // ── Calories & macros ────────────────────────────────────────────────────

  /// Daily calorie target for the plan's required pace, using the given
  /// [weightKgForCalc] as the current bodyweight input to BMR (the trend
  /// weight when available, else the plan's start weight).
  static double dailyCaloriesFor(
    WeightGoalPlan plan, {
    required double weightKgForCalc,
    double? weeklyRateOverrideKg,
    String? goalDirectionOverride,
  }) {
    final calc = ProfileCalculations(
      gender: plan.gender,
      age: plan.age,
      heightCm: plan.heightCm,
      weightKg: weightKgForCalc,
      targetWeightKg: plan.targetWeightKg,
      fitnessGoal: goalDirectionOverride ?? plan.goalDirection,
      activityLevel: plan.activityLevel,
      weeklyRateKg: weeklyRateOverrideKg ?? plan.requiredWeeklyRateKg,
    );
    return calc.dailyCalories;
  }

  /// Macro refinement per the Coach's rules:
  ///  - cut: protein ≥1.8 g/kg, bumped to 2.0 g/kg if the loss pace is
  ///    faster than 0.5 kg/wk
  ///  - build: 2.0 g/kg
  ///  - fat: 28% of calories, floored near 0.6 g/kg when calories allow
  ///  - carbs: remainder
  ///
  /// [caloriesOverride] replaces the plan's daily target with a given day's
  /// calories (a re-banked eating day, fasting spec §5.1). Protein stays at
  /// the plan's g/kg, so the extra calories go to fat and carbs.
  static MacroTargets macrosFor(
    WeightGoalPlan plan, {
    required double weightKgForCalc,
    double? weeklyRateOverrideKg,
    String? goalDirectionOverride,
    double? caloriesOverride,
  }) {
    final goal = goalDirectionOverride ?? plan.goalDirection;
    final rate = weeklyRateOverrideKg ?? plan.requiredWeeklyRateKg;
    final calories =
        caloriesOverride ??
        dailyCaloriesFor(
          plan,
          weightKgForCalc: weightKgForCalc,
          weeklyRateOverrideKg: rate,
          goalDirectionOverride: goal,
        );

    double proteinPerKg;
    if (goal == 'build') {
      proteinPerKg = 2.0;
    } else if (goal == 'lose') {
      proteinPerKg = rate > 0.5 ? 2.0 : 1.8;
    } else {
      proteinPerKg = 1.8;
    }
    final protein = weightKgForCalc * proteinPerKg;

    var fat = calories * 0.28 / 9;
    final minFat = weightKgForCalc * 0.6;
    // Only raise fat toward the floor if calories allow without pushing
    // carbs negative.
    if (fat < minFat) {
      final carbsAtMinFat = (calories - protein * 4 - minFat * 9) / 4;
      if (carbsAtMinFat >= 0) fat = minFat;
    }

    final carbs = max(0.0, (calories - protein * 4 - fat * 9) / 4);

    return MacroTargets(
      dailyCalories: calories,
      proteinG: protein,
      fatG: fat,
      carbsG: carbs,
    );
  }

  // ── Trend & check-in replay ──────────────────────────────────────────────

  static double _weeksBetween(DateTime a, DateTime b) =>
      max(b.difference(a).inHours / (24.0 * 7.0), _kMinWeeks);

  /// Signed "progress so far" toward the goal direction: positive means
  /// movement in the intended direction (down for lose, up for build).
  static double _progressMagnitude(
    String goalDirection,
    double fromKg,
    double toKg,
  ) {
    if (goalDirection == 'build') return toKg - fromKg;
    return fromKg - toKg; // lose (and maintenance, unused for rate calc)
  }

  /// Replays every logged weigh-in since [plan.startDate] into a sequence
  /// of check-ins, each carrying a ~7-day trend weight and both the
  /// since-start and short-term (vs previous check-in) rates. Returns an
  /// empty list if there are no weigh-ins on/after the plan start date.
  ///
  /// With [fasting] (fasting spec §5.2), fasted weigh-ins are left out of
  /// each window when at least one other weigh-in remains, and a fasted
  /// weigh-in left out that way adds no check-in of its own: the trend has
  /// nothing new. When every weigh-in in a window is fasted they are used,
  /// and the check-in is provisional ([_CheckIn.fastedOnly]).
  static _Replay _computeCheckIns(
    WeightGoalPlan plan,
    List<BodyweightEntry> weighIns, [
    FastingContext? fasting,
  ]) {
    final sincePlan =
        weighIns.where((w) => !w.date.isBefore(plan.startDate)).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (sincePlan.isEmpty) return const _Replay([]);

    final fasted = fasting == null
        ? null
        : [for (final w in sincePlan) fasting.checkWeighIn(w).fasted];

    final checkIns = <_CheckIn>[];
    var prevTrend = plan.startWeightKg;
    var prevDate = plan.startDate;
    var lastLeftOut = false;

    for (var i = 0; i < sincePlan.length; i++) {
      final date = sincePlan[i].date;
      final windowStart = date.subtract(const Duration(days: 7));
      var window = sincePlan
          .sublist(0, i + 1)
          .where((w) => !w.date.isBefore(windowStart))
          .toList();
      var fastedOnly = false;
      lastLeftOut = false;
      if (fasted != null) {
        final fed = [
          for (var j = 0; j <= i; j++)
            if (!fasted[j] && !sincePlan[j].date.isBefore(windowStart))
              sincePlan[j],
        ];
        if (fed.isEmpty) {
          fastedOnly = true;
        } else if (fasted[i]) {
          lastLeftOut = true;
          continue;
        } else {
          window = fed;
        }
      }
      final trendWeight =
          window.map((w) => w.weightKg).reduce((a, b) => a + b) / window.length;

      final elapsedWeeks = _weeksBetween(plan.startDate, date);
      final actualRate =
          _progressMagnitude(
            plan.goalDirection,
            plan.startWeightKg,
            trendWeight,
          ) /
          elapsedWeeks;

      final shortTermWeeks = _weeksBetween(prevDate, date);
      final shortTermRate =
          _progressMagnitude(plan.goalDirection, prevTrend, trendWeight) /
          shortTermWeeks;

      checkIns.add(
        _CheckIn(
          date: date,
          trendWeightKg: trendWeight,
          isProvisional: i == 0 || fastedOnly,
          elapsedWeeks: elapsedWeeks,
          actualRateKgPerWeek: actualRate,
          shortTermRateKgPerWeek: shortTermRate,
          fastedOnly: fastedOnly,
        ),
      );

      prevTrend = trendWeight;
      prevDate = date;
    }
    return _Replay(
      checkIns,
      lastCheck: fasting?.checkWeighIn(sincePlan.last),
      lastLeftOut: lastLeftOut,
    );
  }

  /// Classifies a single check-in's raw off-track direction (before the
  /// two-consecutive confirmation rule is applied). Returns null for
  /// on-track.
  static String? _rawDirection(
    WeightGoalPlan plan,
    double plannedRate,
    double tolerance,
    double actualRate,
  ) {
    final diff = actualRate - plannedRate;
    if (diff < -tolerance) return 'behind';
    if (diff > tolerance) {
      final level = paceWarningFor(plan.goalDirection, actualRate.abs());
      if (level == 'danger') return 'unsafe';
      if (level == 'warn') return 'tooFast';
      return 'ahead';
    }
    return null; // on track
  }

  // ── Public evaluation entry point ───────────────────────────────────────

  /// Evaluates the current coaching status for [plan] against the full
  /// history of [weighIns] (any order — sorted internally). [now] defaults
  /// to [DateTime.now] and only affects the projected/expected-today figure
  /// when there are no weigh-ins yet.
  ///
  /// [fasting] brings fasting into the calculation (fasting spec §5): fasted
  /// weigh-ins leave the trend, today's calories follow the week's fast
  /// days, and in `extra` mode the expected weight and the verdict use the
  /// effective pace. Without it the result is exactly what it was before
  /// fasting existed. Nothing here moves the target date or applies a
  /// calorie change (FR-025).
  static WeightGoalProgress evaluate({
    required WeightGoalPlan? plan,
    required List<BodyweightEntry> weighIns,
    DateTime? now,
    FastingContext? fasting,
  }) {
    if (plan == null) return WeightGoalProgress.noPlan;
    final today = now ?? DateTime.now();

    final replay = _computeCheckIns(plan, weighIns, fasting);
    final checkIns = replay.checkIns;
    if (fasting == null) {
      return _evaluateCore(plan, weighIns, today, checkIns);
    }

    final trendForCalc = checkIns.isNotEmpty
        ? checkIns.last.trendWeightKg
        : plan.startWeightKg;
    final baseKcal = dailyCaloriesFor(plan, weightKgForCalc: trendForCalc);
    final projection = _FastingProjection.of(
      plan: plan,
      fasting: fasting,
      baseKcal: baseKcal,
      horizon: [
        plan.targetDate,
        today,
        for (final w in weighIns) w.date,
      ].reduce((a, b) => a.isAfter(b) ? a : b),
    );
    final core = _evaluateCore(
      plan,
      weighIns,
      today,
      checkIns,
      fasting: fasting,
      projection: projection,
    );
    return _applyFasting(
      core,
      plan: plan,
      fasting: fasting,
      replay: replay,
      today: today,
      trendForCalc: trendForCalc,
      baseKcal: baseKcal,
      projection: projection,
    );
  }

  /// The coaching evaluation itself. [fasting] and [projection] are null on
  /// the no-fasting path, which then matches the pre-fasting behaviour
  /// exactly.
  static WeightGoalProgress _evaluateCore(
    WeightGoalPlan plan,
    List<BodyweightEntry> weighIns,
    DateTime today,
    List<_CheckIn> checkIns, {
    FastingContext? fasting,
    _FastingProjection? projection,
  }) {
    final weeksRemaining = max(
      plan.targetDate.difference(today).inHours / (24.0 * 7.0),
      0.0,
    );

    // No / single reading → provisional "building trend" state (FR-016).
    if (checkIns.length < 2) {
      final trend = checkIns.isNotEmpty
          ? checkIns.last.trendWeightKg
          : plan.startWeightKg;
      final macros = macrosFor(plan, weightKgForCalc: trend);
      return WeightGoalProgress(
        verdict: WeightGoalVerdict.buildingTrend,
        message: checkIns.isEmpty
            ? 'Log your first weigh-in to start tracking progress toward your goal.'
            : 'One scale reading can be noisy — log a couple more weigh-ins to '
                  'see a reliable trend.',
        isProvisional: true,
        trendWeightKg: trend,
        expectedWeightTodayKg: _expectedAt(plan, projection, today),
        dailyCalories: macros.dailyCalories,
        proteinG: macros.proteinG,
        fatG: macros.fatG,
        carbsG: macros.carbsG,
        weeksRemaining: weeksRemaining,
        progressFraction: _progressFraction(plan, trend),
        chartPoints: _chartPoints(
          plan,
          weighIns,
          today,
          fasting: fasting,
          projection: projection,
        ),
      );
    }

    final current = checkIns.last;
    final previous = checkIns[checkIns.length - 2];
    final macros = macrosFor(plan, weightKgForCalc: current.trendWeightKg);
    final expectedToday = _expectedAt(plan, projection, today);
    final progressFraction = _progressFraction(plan, current.trendWeightKg);
    final chartPoints = _chartPoints(
      plan,
      weighIns,
      today,
      fasting: fasting,
      projection: projection,
    );

    // ── Goal reached (FR-024) — checked before pace classification ────────
    // A trend built only from fasted weigh-ins is too light to call it.
    if (!plan.isMaintenance && !current.fastedOnly) {
      final band = max(0.3, plan.targetWeightKg * 0.005);
      if ((current.trendWeightKg - plan.targetWeightKg).abs() <= band) {
        return WeightGoalProgress(
          verdict: WeightGoalVerdict.goalReached,
          message:
              "You've reached your goal weight! Consider switching to "
              'maintenance to keep your calorie and macro targets accurate.',
          trendWeightKg: current.trendWeightKg,
          expectedWeightTodayKg: expectedToday,
          dailyCalories: macros.dailyCalories,
          proteinG: macros.proteinG,
          fatG: macros.fatG,
          carbsG: macros.carbsG,
          weeksRemaining: weeksRemaining,
          progressFraction: progressFraction,
          chartPoints: chartPoints,
        );
      }
    }

    // ── Maintenance band (FR-019) ──────────────────────────────────────────
    if (plan.isMaintenance) {
      final band = max(0.5, current.trendWeightKg * 0.01);
      final diff = current.trendWeightKg - plan.startWeightKg;
      if (diff.abs() <= band) {
        return WeightGoalProgress(
          verdict: WeightGoalVerdict.maintenanceOnTrack,
          message:
              'Your weight is stable — right where you want it. No '
              'change needed.',
          trendWeightKg: current.trendWeightKg,
          expectedWeightTodayKg: expectedToday,
          plannedRateKgPerWeek: 0,
          actualRateKgPerWeek: 0,
          dailyCalories: macros.dailyCalories,
          proteinG: macros.proteinG,
          fatG: macros.fatG,
          carbsG: macros.carbsG,
          weeksRemaining: weeksRemaining,
          progressFraction: progressFraction,
          chartPoints: chartPoints,
        );
      }
      // Drifted outside the maintenance band: reuse the behind/ahead
      // vocabulary (drifted down = eat more, drifted up = eat less), with
      // the same two-consecutive-check-in confirmation rule.
      final direction = diff < 0 ? 'behind' : 'ahead';
      final prevDiff = previous.trendWeightKg - plan.startWeightKg;
      final prevDirection = prevDiff.abs() <= band
          ? null
          : (prevDiff < 0 ? 'behind' : 'ahead');
      final confirmed = prevDirection == direction;
      final delta = direction == 'behind' ? 100 : -100;
      return WeightGoalProgress(
        verdict: direction == 'behind'
            ? WeightGoalVerdict.behind
            : WeightGoalVerdict.ahead,
        message: direction == 'behind'
            ? (confirmed
                  ? "You've drifted below your maintenance range — try eating "
                        'about 100 kcal/day more.'
                  : "You're a little below your maintenance range. Keep an eye "
                        'on it at your next weigh-in.')
            : (confirmed
                  ? "You've drifted above your maintenance range — try eating "
                        'about 100 kcal/day less.'
                  : "You're a little above your maintenance range. Keep an eye "
                        'on it at your next weigh-in.'),
        isConfirmed: confirmed,
        suggestedKcalDelta: delta,
        trendWeightKg: current.trendWeightKg,
        expectedWeightTodayKg: expectedToday,
        plannedRateKgPerWeek: 0,
        actualRateKgPerWeek: current.actualRateKgPerWeek,
        dailyCalories: macros.dailyCalories,
        proteinG: macros.proteinG,
        fatG: macros.fatG,
        carbsG: macros.carbsG,
        weeksRemaining: weeksRemaining,
        progressFraction: progressFraction,
        chartPoints: chartPoints,
      );
    }

    // ── Plateau (FR-023) — flat short-term trend for ~2 consecutive check-ins ─
    // The comparison pace: the plan's rate, or in `extra` fasting mode the
    // average pace the expected-weight line asks for up to the check-in.
    double plannedRateAt(_CheckIn c) =>
        projection?.averageRateTo(c.date) ?? plan.requiredWeeklyRateKg;

    if (!current.fastedOnly &&
        current.shortTermRateKgPerWeek.abs() < 0.10 &&
        previous.shortTermRateKgPerWeek.abs() < 0.10) {
      return WeightGoalProgress(
        verdict: WeightGoalVerdict.plateau,
        message:
            'Your trend has been flat for a couple of check-ins. '
            'Consider adjusting your calories or extending your target date.',
        trendWeightKg: current.trendWeightKg,
        expectedWeightTodayKg: expectedToday,
        plannedRateKgPerWeek: plannedRateAt(current),
        actualRateKgPerWeek: current.actualRateKgPerWeek,
        toleranceKgPerWeek: toleranceKgPerWeek(plannedRateAt(current)),
        dailyCalories: macros.dailyCalories,
        proteinG: macros.proteinG,
        fatG: macros.fatG,
        carbsG: macros.carbsG,
        weeksRemaining: weeksRemaining,
        progressFraction: progressFraction,
        chartPoints: chartPoints,
      );
    }

    // ── Rate-based classification (FR-017 / FR-018) ────────────────────────
    final plannedRate = plannedRateAt(current);
    final tolerance = toleranceKgPerWeek(plannedRate);
    final rawDirection = _rawDirection(
      plan,
      plannedRate,
      tolerance,
      current.actualRateKgPerWeek,
    );

    if (rawDirection == null) {
      return WeightGoalProgress(
        verdict: WeightGoalVerdict.onTrack,
        message: "You're on track — no calorie change needed.",
        trendWeightKg: current.trendWeightKg,
        expectedWeightTodayKg: expectedToday,
        plannedRateKgPerWeek: plannedRate,
        actualRateKgPerWeek: current.actualRateKgPerWeek,
        toleranceKgPerWeek: tolerance,
        dailyCalories: macros.dailyCalories,
        proteinG: macros.proteinG,
        fatG: macros.fatG,
        carbsG: macros.carbsG,
        weeksRemaining: weeksRemaining,
        progressFraction: progressFraction,
        chartPoints: chartPoints,
      );
    }

    final prevPlannedRate = plannedRateAt(previous);
    final prevRawDirection = _rawDirection(
      plan,
      prevPlannedRate,
      toleranceKgPerWeek(prevPlannedRate),
      previous.actualRateKgPerWeek,
    );
    // "unsafe" is urgent enough to surface immediately rather than waiting
    // for a second check-in — it's guidance only (FR-025), never an
    // automatic plan change. A check-in built only from fasted weigh-ins
    // never counts toward a confirmation (fasting spec §5.2).
    final confirmed =
        rawDirection == 'unsafe' ||
        (!previous.fastedOnly && prevRawDirection == rawDirection);

    final isBuild = plan.goalDirection == 'build';
    int delta;
    String message;
    WeightGoalVerdict verdict;
    switch (rawDirection) {
      case 'behind':
        verdict = WeightGoalVerdict.behind;
        delta = isBuild ? 150 : -150;
        message = confirmed
            ? "You're behind pace — try eating about ${delta.abs()} kcal/day "
                  '${isBuild ? 'more' : 'less'} to get back on track.'
            : "You're a little behind pace this check-in. If it continues "
                  'next time, try eating about ${delta.abs()} kcal/day '
                  '${isBuild ? 'more' : 'less'}.';
        break;
      case 'ahead':
        verdict = WeightGoalVerdict.ahead;
        delta = isBuild ? -100 : 100;
        message = confirmed
            ? "You're ahead of pace — try eating about ${delta.abs()} kcal/day "
                  '${isBuild ? 'less' : 'more'} to settle back onto plan.'
            : "You're a little ahead of pace this check-in. If it continues "
                  'next time, try eating about ${delta.abs()} kcal/day '
                  '${isBuild ? 'less' : 'more'}.';
        break;
      case 'tooFast':
        verdict = WeightGoalVerdict.tooFast;
        delta = isBuild ? -100 : 100;
        message = confirmed
            ? "You're gaining/losing faster than is comfortable — try eating "
                  'about ${delta.abs()} kcal/day ${isBuild ? 'less' : 'more'}.'
            : 'This check-in came in faster than planned. Keep an eye on it — '
                  'if it continues, try eating about ${delta.abs()} kcal/day '
                  '${isBuild ? 'less' : 'more'}.';
        break;
      case 'unsafe':
      default:
        verdict = WeightGoalVerdict.unsafe;
        delta = isBuild ? -100 : 100;
        message =
            'Your pace has moved into an unsafe range — try eating '
            'about ${delta.abs()} kcal/day ${isBuild ? 'less' : 'more'}, or '
            'extend your target date.';
        break;
    }

    return WeightGoalProgress(
      verdict: verdict,
      message: message,
      isConfirmed: confirmed,
      suggestedKcalDelta: delta,
      trendWeightKg: current.trendWeightKg,
      expectedWeightTodayKg: expectedToday,
      plannedRateKgPerWeek: plannedRate,
      actualRateKgPerWeek: current.actualRateKgPerWeek,
      toleranceKgPerWeek: tolerance,
      dailyCalories: macros.dailyCalories,
      proteinG: macros.proteinG,
      fatG: macros.fatG,
      carbsG: macros.carbsG,
      weeksRemaining: weeksRemaining,
      progressFraction: progressFraction,
      chartPoints: chartPoints,
    );
  }

  // ── Fasting (fasting spec §5) ──────────────────────────────────────────

  /// The direction the fasting rules see: a maintenance plan never takes
  /// the `extra` mode, whatever its stored goal.
  static String _fastingDirection(WeightGoalPlan plan) =>
      plan.isMaintenance ? 'maintain' : plan.goalDirection;

  /// Adds the fasting results to [core]: the §5.2 coach line (and the
  /// provisional fallback), today's and the week's targets (§5.1), the
  /// effective pace and projected goal date (§5.3), and the chart's
  /// fast-day markers.
  static WeightGoalProgress _applyFasting(
    WeightGoalProgress core, {
    required WeightGoalPlan plan,
    required FastingContext fasting,
    required _Replay replay,
    required DateTime today,
    required double trendForCalc,
    required double baseKcal,
    required _FastingProjection? projection,
  }) {
    var result = core;
    final last = replay.lastCheck;
    final current = replay.checkIns.isEmpty ? null : replay.checkIns.last;

    if (last != null && last.fasted && replay.lastLeftOut) {
      result = result.copyWith(
        message:
            '${_fastedLead(last)}, so the trend leaves it out. '
            '${core.message}',
      );
    } else if (current != null && current.fastedOnly) {
      // Every weigh-in in the window was fasted: the trend had to use them,
      // so the check-in is provisional and never confirms a calorie change.
      result = result.copyWith(
        message:
            '${last != null && last.fasted ? '${_fastedLead(last)}. ' : ''}'
            'Every weigh-in this week was fasted, so this check-in is '
            'provisional: no calorie change until you log one after a normal '
            'day.',
        isProvisional: true,
        isConfirmed: false,
        suggestedKcalDelta: () => null,
      );
    }

    if (last != null) {
      final length = last.fastLength;
      result = result.copyWith(
        lastWeighInCheck: last,
        lastWeighInFastedHours: last.fasted && length != null
            ? length.inMinutes / 60
            : null,
      );
    }

    if (!fasting.isActive) return result;

    final direction = _fastingDirection(plan);
    final weekTargets = FastingCalculations.dayTargets(
      weekStart: today,
      baseKcal: baseKcal,
      schedule: fasting.schedule,
      days: fasting.days,
      mode: fasting.calorieMode,
      goalDirection: direction,
      now: today,
      eatingMacros: (kcal) {
        final m = macrosFor(
          plan,
          weightKgForCalc: trendForCalc,
          caloriesOverride: kcal,
        );
        return DayMacros(proteinG: m.proteinG, fatG: m.fatG, carbsG: m.carbsG);
      },
    );
    final todayTarget = weekTargets.firstWhere((d) => _isSameDay(d.day, today));
    final macros = todayTarget.macros!;
    return result.copyWith(
      weekTargets: weekTargets,
      todayTarget: todayTarget,
      dailyCalories: todayTarget.kcal,
      proteinG: macros.proteinG,
      fatG: macros.fatG,
      carbsG: macros.carbsG,
      effectiveWeeklyRateKg: FastingCalculations.effectiveWeeklyRate(
        plannedRateKg: plan.requiredWeeklyRateKg,
        goalDirection: direction,
        schedule: fasting.schedule,
        mode: fasting.calorieMode,
        baseKcal: baseKcal,
      ),
      projectedGoalDate: projection?.goalDate,
      fastDayMarkers: _fastDayMarkers(plan, fasting, today),
    );
  }

  /// The start of the coach line about a fasted latest weigh-in.
  static String _fastedLead(FastedWeighInCheck check) => switch (check.reason) {
    FastedWeighInReason.timedFast =>
      'Your last weigh-in came after a '
          '${check.fastLength?.inHours ?? kFastedWeighInMinHours.round()} h '
          'fast',
    FastedWeighInReason.fastDay => 'Your last weigh-in was on a fast day',
    FastedWeighInReason.morningAfterFastDay =>
      'Your last weigh-in was the morning after a fast day',
    FastedWeighInReason.timeRestrictedDay =>
      'Your last weigh-in came late on a time-restricted day',
    FastedWeighInReason.override ||
    null => 'You marked your last weigh-in as fasted',
  };

  /// Fasted fast days from the plan start to today, for the chart's x-axis
  /// ticks.
  static List<ResolvedFastDay> _fastDayMarkers(
    WeightGoalPlan plan,
    FastingContext fasting,
    DateTime today,
  ) {
    final markers = <ResolvedFastDay>[];
    final last = fastingDateOnly(today);
    for (
      var day = fastingDateOnly(plan.startDate);
      !day.isAfter(last);
      day = fastingAddDays(day, 1)
    ) {
      final fd = FastingCalculations.resolveFastDay(
        day,
        fasting.schedule,
        fasting.days,
      );
      if (fd != null && fd.isFasting) markers.add(fd);
    }
    return markers;
  }

  // ── Chart / expected-weight helpers ─────────────────────────────────────

  /// The expected weight at [date]: the plan's line, or with an `extra`
  /// fasting [projection] the line at the effective pace.
  static double _expectedAt(
    WeightGoalPlan plan,
    _FastingProjection? projection,
    DateTime date,
  ) => projection?.expectedAt(date) ?? _expectedWeightAt(plan, date);

  static double _expectedWeightAt(WeightGoalPlan plan, DateTime date) {
    if (plan.isMaintenance) return plan.startWeightKg;
    final elapsedWeeks = _weeksBetween(plan.startDate, date);
    final signed = plan.goalDirection == 'build'
        ? plan.requiredWeeklyRateKg
        : -plan.requiredWeeklyRateKg;
    final clampedWeeks = min(
      elapsedWeeks,
      plan.targetDate.difference(plan.startDate).inHours / 168.0,
    );
    return plan.startWeightKg + signed * clampedWeeks;
  }

  static double? _progressFraction(WeightGoalPlan plan, double trendWeightKg) {
    if (plan.isMaintenance) return null;
    final totalDistance = (plan.targetWeightKg - plan.startWeightKg).abs();
    if (totalDistance < 0.01) return null;
    final covered = plan.goalDirection == 'build'
        ? trendWeightKg - plan.startWeightKg
        : plan.startWeightKg - trendWeightKg;
    return (covered / totalDistance).clamp(0.0, 1.0);
  }

  /// Builds the actual-vs-projected series for the trend chart: the
  /// projected goal line spans plan start → target date; actual points are
  /// the logged weigh-ins on/after the plan start.
  ///
  /// Points that fall on the same calendar day are collapsed to one (see
  /// [_collapseSameDay]) — this matters most right after goal setup, when
  /// the user's "current weight" is stored both as [WeightGoalPlan.startWeightKg]
  /// and as a bodyweight entry dated today, which would otherwise render as
  /// two points on the same day.
  ///
  /// With [fasting], fasted weigh-ins are marked [WeightChartPoint.fasted];
  /// with an `extra` [projection], projected-only points at the schedule's
  /// anchor and the projected goal date keep the line's bends.
  static List<WeightChartPoint> _chartPoints(
    WeightGoalPlan plan,
    List<BodyweightEntry> weighIns,
    DateTime today, {
    FastingContext? fasting,
    _FastingProjection? projection,
  }) {
    final actual =
        weighIns.where((w) => !w.date.isBefore(plan.startDate)).toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    final raw = <_RawChartPoint>[
      _RawChartPoint(
        point: WeightChartPoint(
          date: plan.startDate,
          actualKg: plan.startWeightKg,
          projectedKg: plan.startWeightKg,
        ),
        isSynthetic: true,
      ),
    ];
    for (final entry in actual) {
      raw.add(
        _RawChartPoint(
          point: WeightChartPoint(
            date: entry.date,
            actualKg: entry.weightKg,
            projectedKg: _expectedAt(plan, projection, entry.date),
            fasted: fasting != null && fasting.checkWeighIn(entry).fasted,
          ),
          isSynthetic: false,
        ),
      );
    }

    final points = _collapseSameDay(raw);

    if (projection != null) {
      for (final bend in [projection.anchor, projection.goalDate]) {
        if (bend == null ||
            !bend.isAfter(points.first.date) ||
            !bend.isBefore(plan.targetDate) ||
            points.any((p) => _isSameDay(p.date, bend))) {
          continue;
        }
        final point = WeightChartPoint(
          date: bend,
          actualKg: null,
          projectedKg: projection.expectedAt(bend),
        );
        final at = points.indexWhere((p) => p.date.isAfter(bend));
        if (at == -1) {
          points.add(point);
        } else {
          points.insert(at, point);
        }
      }
    }

    // Extend the projected line to the target date even without a weigh-in
    // logged there yet.
    if (plan.targetDate.isAfter(points.last.date)) {
      points.add(
        WeightChartPoint(
          date: plan.targetDate,
          actualKg: null,
          projectedKg: _expectedAt(plan, projection, plan.targetDate),
        ),
      );
    }
    return points;
  }

  /// Collapses chart points that share a calendar day (ignoring time-of-day)
  /// into a single point. A logged weigh-in always wins over the synthetic
  /// plan-start point; when several real weigh-ins land on the same day,
  /// the last one (chronologically) wins.
  static List<WeightChartPoint> _collapseSameDay(List<_RawChartPoint> raw) {
    final collapsed = <_RawChartPoint>[];
    for (final entry in raw) {
      final idx = collapsed.indexWhere(
        (c) => _isSameDay(c.point.date, entry.point.date),
      );
      if (idx == -1) {
        collapsed.add(entry);
        continue;
      }
      final existing = collapsed[idx];
      if (!(existing.isSynthetic == false && entry.isSynthetic == true)) {
        collapsed[idx] = entry;
      }
    }
    return collapsed.map((c) => c.point).toList();
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Internal helper pairing a [WeightChartPoint] with whether it was the
/// synthetic plan-start point (as opposed to a real logged weigh-in), used
/// only while collapsing same-day points in [_chartPoints].
class _RawChartPoint {
  final WeightChartPoint point;
  final bool isSynthetic;
  const _RawChartPoint({required this.point, required this.isSynthetic});
}

/// The expected-weight line of a `lose` plan whose fast days are an extra
/// deficit (fasting spec §5.3, `extra` mode): the plan's own line, less the
/// fast days' extra loss from [anchor] (`fastingScheduleSince`, never before
/// the plan start) on, stopping at the target weight.
///
/// Each plan week's extra deficit is `Σ(T − k)` of its fast days as logged
/// (`FastingCalculations.weekExtraDeficitKcal`): a broken or skipped day adds
/// nothing, and a planned day with no row counts as fasted, so past weeks
/// follow the logs and later weeks the schedule. A week's deficit is spread
/// evenly over its days from [anchor] on.
class _FastingProjection {
  final WeightGoalPlan plan;
  final DateTime anchor;
  final List<_ExtraSegment> _segments;

  /// The planned extra loss per week, used past the last segment.
  final double _plannedWeekKg;

  /// The first day the line reaches the target weight; the target date at
  /// the latest.
  DateTime? goalDate;

  _FastingProjection._(
    this.plan,
    this.anchor,
    this._segments,
    this._plannedWeekKg,
  );

  /// The projection, or null when fast days are not an extra deficit (a
  /// `rebank` schedule, no fast days, or a plan that is not losing).
  static _FastingProjection? of({
    required WeightGoalPlan plan,
    required FastingContext fasting,
    required double baseKcal,
    required DateTime horizon,
  }) {
    final schedule = fasting.schedule;
    if (schedule == null ||
        !schedule.hasFastDays ||
        schedule.calorieMode != FastingCalorieMode.extra ||
        WeightGoalCalculations._fastingDirection(plan) != 'lose') {
      return null;
    }
    final since = schedule.since;
    final sinceDay = since == null ? null : fastingDateOnly(since);
    final anchor = sinceDay == null || sinceDay.isBefore(plan.startDate)
        ? plan.startDate
        : sinceDay;

    final segments = <_ExtraSegment>[];
    final end = fastingAddDays(fastingWeekStartOf(horizon), 7);
    var segStart = anchor;
    while (segStart.isBefore(end)) {
      final weekStart = fastingWeekStartOf(segStart);
      final weekEnd = fastingAddDays(weekStart, 7);
      double kcal;
      if (segStart == weekStart) {
        kcal = FastingCalculations.weekExtraDeficitKcal(
          weekStart: weekStart,
          baseKcal: baseKcal,
          schedule: schedule,
          days: fasting.days,
        );
      } else {
        // The anchor's week counts only its days from the anchor on.
        kcal = 0;
        for (
          var day = fastingDateOnly(segStart);
          day.isBefore(weekEnd);
          day = fastingAddDays(day, 1)
        ) {
          final fd = FastingCalculations.resolveFastDay(
            day,
            schedule,
            fasting.days,
          );
          final k = fd?.kcal;
          if (fd == null || !fd.isFasting || k == null) continue;
          kcal += max(0.0, baseKcal - k);
        }
      }
      segments.add(
        _ExtraSegment(segStart, weekEnd, kcal / kKcalPerKgBodyweight),
      );
      segStart = weekEnd;
    }

    final effective = FastingCalculations.effectiveWeeklyRate(
      plannedRateKg: plan.requiredWeeklyRateKg,
      goalDirection: 'lose',
      schedule: schedule,
      mode: FastingCalorieMode.extra,
      baseKcal: baseKcal,
    );
    final projection = _FastingProjection._(
      plan,
      anchor,
      segments,
      effective - plan.requiredWeeklyRateKg,
    );

    for (
      var day = fastingAddDays(fastingDateOnly(plan.startDate), 1);
      !day.isAfter(plan.targetDate);
      day = fastingAddDays(day, 1)
    ) {
      if (projection._unclampedAt(day) <= plan.targetWeightKg + 1e-9) {
        projection.goalDate = day;
        break;
      }
    }
    projection.goalDate ??= plan.targetDate;
    return projection;
  }

  /// The extra loss (kg) from [anchor] to [date].
  double extraKgTo(DateTime date) {
    if (!date.isAfter(anchor)) return 0;
    var kg = 0.0;
    for (final seg in _segments) {
      if (!date.isAfter(seg.start)) return kg;
      final length = seg.end.difference(seg.start).inMinutes;
      final upTo = date.isBefore(seg.end) ? date : seg.end;
      kg += seg.kg * upTo.difference(seg.start).inMinutes / length;
      if (date.isBefore(seg.end)) return kg;
    }
    final lastEnd = _segments.isEmpty ? anchor : _segments.last.end;
    return kg +
        _plannedWeekKg * date.difference(lastEnd).inMinutes / (7 * 24 * 60);
  }

  double _unclampedAt(DateTime date) =>
      WeightGoalCalculations._expectedWeightAt(plan, date) - extraKgTo(date);

  /// The expected weight at [date], never below the target weight.
  double expectedAt(DateTime date) =>
      max(plan.targetWeightKg, _unclampedAt(date));

  /// The average weekly loss the line asks for from the plan start to
  /// [date]: what the verdict compares the actual pace with.
  double averageRateTo(DateTime date) =>
      (plan.startWeightKg - expectedAt(date)) /
      WeightGoalCalculations._weeksBetween(plan.startDate, date);
}

/// One plan week (or the anchor's part of one) and its extra loss in kg.
class _ExtraSegment {
  final DateTime start;
  final DateTime end;
  final double kg;

  const _ExtraSegment(this.start, this.end, this.kg);
}
