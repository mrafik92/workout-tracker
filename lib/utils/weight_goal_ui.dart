import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'weight_goal_calculations.dart';

/// Shared colour and label for a [WeightGoalVerdict], so the Weight Hub, the
/// post-weigh-in status and Today's bodyweight card agree on wording.
///
/// Colours are the meaning tokens only (spec §2.4): `success` when the
/// plan is working (on track, ahead, stable, goal reached), `warning` when
/// it needs attention (behind, too fast, plateau), `danger` for an unsafe
/// pace, and `textMuted` while there is nothing to judge yet. The verdict
/// is always written out, so meaning never rests on colour alone.
class WeightGoalStatusStyle {
  final Color color;
  final String label;

  const WeightGoalStatusStyle({required this.color, required this.label});

  static WeightGoalStatusStyle of(WeightGoalVerdict verdict, AppColors colors) {
    return switch (verdict) {
      WeightGoalVerdict.noPlan => WeightGoalStatusStyle(
        color: colors.textMuted,
        label: 'No goal set',
      ),
      WeightGoalVerdict.buildingTrend => WeightGoalStatusStyle(
        color: colors.textMuted,
        label: 'Building trend',
      ),
      WeightGoalVerdict.onTrack => WeightGoalStatusStyle(
        color: colors.success,
        label: 'On track',
      ),
      WeightGoalVerdict.ahead => WeightGoalStatusStyle(
        color: colors.success,
        label: 'Ahead of pace',
      ),
      WeightGoalVerdict.behind => WeightGoalStatusStyle(
        color: colors.warning,
        label: 'Behind pace',
      ),
      WeightGoalVerdict.tooFast => WeightGoalStatusStyle(
        color: colors.warning,
        label: 'Too fast',
      ),
      WeightGoalVerdict.unsafe => WeightGoalStatusStyle(
        color: colors.danger,
        label: 'Unsafe pace',
      ),
      WeightGoalVerdict.plateau => WeightGoalStatusStyle(
        color: colors.warning,
        label: 'Plateau',
      ),
      WeightGoalVerdict.maintenanceOnTrack => WeightGoalStatusStyle(
        color: colors.success,
        label: 'Stable',
      ),
      WeightGoalVerdict.goalReached => WeightGoalStatusStyle(
        color: colors.success,
        label: 'Goal reached',
      ),
    };
  }
}

/// Whether a higher bodyweight is better for [goalDirection], for colouring
/// a [Delta]: false on a cut, true on a build, null (neither) on
/// maintenance.
bool? higherWeightIsBetter(String goalDirection) => switch (goalDirection) {
  'lose' => false,
  'build' => true,
  _ => null,
};

/// The calorie change a coaching result suggests, in words:
/// "150 kcal/day less", "100 kcal/day more (if it continues)".
String kcalAdviceText(WeightGoalProgress result) {
  final delta = result.suggestedKcalDelta!;
  return '${delta.abs()} kcal/day ${delta >= 0 ? 'more' : 'less'}'
      '${result.isConfirmed ? '' : ' (if it continues)'}';
}
