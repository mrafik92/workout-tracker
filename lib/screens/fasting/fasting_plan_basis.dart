import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/weight_goal_providers.dart';
import '../../utils/weight_goal_calculations.dart';

/// What the fasting screens need from the weight plan to show calorie
/// targets (spec §5.1) and the `extra`-mode pace (§5.3).
class FastingPlanBasis {
  const FastingPlanBasis({
    required this.baseKcal,
    required this.goalDirection,
    required this.plannedRateKg,
  });

  /// The plan's daily target `T`, before fast days move anything.
  final double baseKcal;

  /// `lose`, `build` or `maintain` (a plan with no distance to cover is
  /// `maintain`).
  final String goalDirection;

  /// The plan's own pace, kg a week.
  final double plannedRateKg;

  bool get isLose => goalDirection == 'lose';
}

/// The weight plan's basis for fasting calories, or null without a plan.
///
/// `T` is computed here from the plan and the trend weight, the way the
/// coaching engine does, rather than read from
/// `WeightGoalProgress.dailyCalories`: that field becomes today's
/// (re-banked) target once the coaching engine knows about fasting (F3).
final fastingPlanBasisProvider = Provider<FastingPlanBasis?>((ref) {
  final plan = ref.watch(weightGoalPlanProvider);
  if (plan == null) return null;
  final trend = ref.watch(weightGoalProgressProvider).trendWeightKg;
  return FastingPlanBasis(
    baseKcal: WeightGoalCalculations.dailyCaloriesFor(
      plan,
      weightKgForCalc: trend ?? plan.startWeightKg,
    ),
    goalDirection: plan.isMaintenance ? 'maintain' : plan.goalDirection,
    plannedRateKg: plan.requiredWeeklyRateKg,
  );
});
