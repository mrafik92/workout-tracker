import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'weight_goal_calculations.dart';

/// Shared color/icon/label mapping for [WeightGoalVerdict] so the Weight Hub,
/// the post-weigh-in status card, and the home tile all agree on status
/// treatment. Every status pairs a color with a distinct icon + label so
/// meaning never depends on color alone (accessibility).
class WeightGoalStatusStyle {
  final Color color;
  final IconData icon;
  final String label;

  const WeightGoalStatusStyle(
      {required this.color, required this.icon, required this.label});

  static WeightGoalStatusStyle of(
      WeightGoalVerdict verdict, AppColors colors) {
    final neutral = Colors.white.withValues(alpha: 0.45);
    switch (verdict) {
      case WeightGoalVerdict.noPlan:
        return WeightGoalStatusStyle(
          color: neutral,
          icon: Icons.flag_outlined,
          label: 'No goal set',
        );
      case WeightGoalVerdict.buildingTrend:
        return WeightGoalStatusStyle(
          color: neutral,
          icon: Icons.hourglass_top_rounded,
          label: 'Building trend',
        );
      case WeightGoalVerdict.onTrack:
        return WeightGoalStatusStyle(
          color: colors.accent,
          icon: Icons.check_circle_rounded,
          label: 'On track',
        );
      case WeightGoalVerdict.ahead:
        return WeightGoalStatusStyle(
          color: colors.accentAlt,
          icon: Icons.trending_up_rounded,
          label: 'Ahead of pace',
        );
      case WeightGoalVerdict.behind:
        return WeightGoalStatusStyle(
          color: colors.warning,
          icon: Icons.trending_down_rounded,
          label: 'Behind pace',
        );
      case WeightGoalVerdict.tooFast:
        return WeightGoalStatusStyle(
          color: colors.warning,
          icon: Icons.speed_rounded,
          label: 'Too fast',
        );
      case WeightGoalVerdict.unsafe:
        return WeightGoalStatusStyle(
          color: colors.danger,
          icon: Icons.error_rounded,
          label: 'Unsafe pace',
        );
      case WeightGoalVerdict.plateau:
        return WeightGoalStatusStyle(
          color: colors.warning,
          icon: Icons.trending_flat_rounded,
          label: 'Plateau',
        );
      case WeightGoalVerdict.maintenanceOnTrack:
        return WeightGoalStatusStyle(
          color: colors.accent,
          icon: Icons.check_circle_rounded,
          label: 'Stable',
        );
      case WeightGoalVerdict.goalReached:
        return WeightGoalStatusStyle(
          color: colors.accentAlt,
          icon: Icons.emoji_events_rounded,
          label: 'Goal reached',
        );
    }
  }
}
