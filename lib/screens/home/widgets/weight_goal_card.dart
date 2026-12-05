import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/weight_goal_plan.dart';
import '../../../utils/weight_goal_calculations.dart' show WeightGoalVerdict;
import '../../../providers/user_profile_provider.dart';
import '../../../providers/weight_goal_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../weight/weight_goal_setup_screen.dart';
import '../../weight/weight_hub_screen.dart';
import '../../weight/widgets/weight_hub_cards.dart';

/// Today's bodyweight card in "This week" (FR-027 – FR-030): the latest
/// weight, the goal and the verdict, the recent trend, progress from the
/// start weight to the goal, and what's next (the next weigh-in, today's
/// calories). Without a goal, a prompt to set one. Tapping opens the
/// Weight Hub (or the goal setup when no goal is set).
class WeightGoalCard extends ConsumerWidget {
  const WeightGoalCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.watch(weightGoalHomeViewModelProvider);
    final plan = ref.watch(weightGoalPlanProvider);
    final missingAboutYou = WeightGoalPlan.isMissingAboutYou(
      ref.watch(userProfileProvider).valueOrNull,
    );

    void open() => Navigator.of(context).push(
      glassRoute(
        vm.hasPlan ? const WeightHubScreen() : const WeightGoalSetupScreen(),
      ),
    );

    return AppCard(
      onTap: open,
      child: WeightGoalBody(
        vm: vm,
        plan: plan,
        missingAboutYou: missingAboutYou,
        onSetUp: open,
      ),
    );
  }
}

/// The card's content, data in.
class WeightGoalBody extends StatelessWidget {
  const WeightGoalBody({
    super.key,
    required this.vm,
    required this.plan,
    this.missingAboutYou = false,
    this.onSetUp,
  });

  final WeightGoalHomeViewModel vm;
  final WeightGoalPlan? plan;
  final bool missingAboutYou;

  /// The empty state's action (set a goal, or finish one).
  final VoidCallback? onSetUp;

  /// "Next weigh-in in 3 days · 3782 kcal today", or what to do instead.
  static String nextLine(WeightGoalHomeViewModel vm) => [
    if (vm.verdict == WeightGoalVerdict.goalReached)
      'Choose your next goal'
    else ...[
      if (vm.weighInOverdue)
        'Weigh-in due'
      else if (vm.daysUntilNextWeighIn != null)
        'Next weigh-in ${_inDays(vm.daysUntilNextWeighIn!)}'
      else
        'Log a weigh-in',
      if (vm.todayCalories != null) '${vm.todayCalories!.round()} kcal today',
    ],
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    const header = TileHeader(
      icon: Icons.monitor_weight_outlined,
      title: 'Bodyweight',
    );

    if (!vm.hasPlan) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: AppSpace.md),
          if (missingAboutYou)
            EmptyState.inline(
              icon: Icons.flag_outlined,
              title: 'Finish your weight goal',
              message: 'Add your age and height to see your plan',
              action: TextAction(label: 'Add details', onPressed: onSetUp),
            )
          else
            EmptyState.inline(
              icon: Icons.flag_outlined,
              title: 'Set your weight goal',
              message: 'Get a calorie target and coaching',
              action: TextAction(label: 'Set goal', onPressed: onSetUp),
            ),
        ],
      );
    }

    final t = context.type;
    final current = vm.latestWeightKg ?? vm.trendWeightKg;
    final p = plan;
    double? progress;
    if (p != null && current != null) {
      final span = p.startWeightKg - p.targetWeightKg;
      if (span.abs() >= 0.1) {
        progress = ((p.startWeightKg - current) / span).clamp(0.0, 1.0);
      }
    }
    final trend = [
      for (final point in vm.sparkline)
        if (point.actualKg != null) point.actualKg!,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: AppSpace.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: current != null
                              ? current.toStringAsFixed(1)
                              : '—',
                          style: t.stat,
                        ),
                        TextSpan(text: ' kg', style: t.meta),
                      ],
                    ),
                    maxLines: 1,
                  ),
                  if (p != null) ...[
                    const SizedBox(height: 2),
                    Text('Goal ${_kg(p.targetWeightKg)} kg', style: t.meta),
                  ],
                  const SizedBox(height: AppSpace.xs),
                  WeightVerdictText(vm.verdict),
                ],
              ),
            ),
            if (trend.length >= 2) ...[
              const SizedBox(width: AppSpace.md),
              SizedBox(width: 96, child: Sparkline(values: trend, height: 48)),
            ],
          ],
        ),
        if (progress != null) ...[
          const SizedBox(height: AppSpace.md),
          ProgressBar(value: progress),
        ],
        const SizedBox(height: AppSpace.sm),
        Text(nextLine(vm), style: t.meta),
      ],
    );
  }
}

String _kg(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

String _inDays(int d) => switch (d) {
  <= 0 => 'today',
  1 => 'tomorrow',
  _ => 'in $d days',
};
