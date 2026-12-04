import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/weight_goal_plan.dart';
import '../../../providers/user_profile_provider.dart';
import '../../../providers/weight_goal_providers.dart';
import '../../../utils/weight_goal_calculations.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../weight/weight_goal_setup_screen.dart';
import '../../weight/weight_hub_screen.dart';
import '../../weight/widgets/weight_hub_cards.dart';

/// Today's "Bodyweight" card (FR-027 – FR-030): latest weight, progress
/// from the start weight to the goal and one line of what's next — or an
/// inline empty state. Tapping anywhere opens the Weight Hub (or the goal
/// setup when no goal is set).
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
      child: vm.hasPlan
          ? WeightGoalPlanBody(vm: vm, plan: plan)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.sm,
              children: [
                const CardHeader(label: 'Bodyweight'),
                if (missingAboutYou)
                  EmptyState.inline(
                    icon: Icons.flag_outlined,
                    title: 'Finish your weight goal',
                    message: 'Add your age and height to see your plan',
                    action: TextAction(label: 'Add details', onPressed: open),
                  )
                else
                  EmptyState.inline(
                    icon: Icons.flag_outlined,
                    title: 'Set your weight goal',
                    message: 'Get a calorie target and coaching',
                    action: TextAction(label: 'Set goal', onPressed: open),
                  ),
              ],
            ),
    );
  }
}

/// The card's content when a goal is set, data in.
class WeightGoalPlanBody extends StatelessWidget {
  const WeightGoalPlanBody({super.key, required this.vm, required this.plan});

  final WeightGoalHomeViewModel vm;
  final WeightGoalPlan? plan;

  @override
  Widget build(BuildContext context) {
    final reached = vm.verdict == WeightGoalVerdict.goalReached;
    final current = vm.latestWeightKg ?? vm.trendWeightKg;

    final p = plan;
    double? progress;
    if (p != null && current != null) {
      final span = p.startWeightKg - p.targetWeightKg;
      if (span.abs() >= 0.1) {
        progress = ((p.startWeightKg - current) / span).clamp(0.0, 1.0);
      }
    }

    final meta = [
      if (p != null) 'Goal ${_kg(p.targetWeightKg)} kg',
      if (reached)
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.sm,
      children: [
        CardHeader(
          label: 'Bodyweight',
          trailing: WeightVerdictText(vm.verdict),
        ),
        StatBlock(
          value: current != null ? current.toStringAsFixed(1) : '—',
          unit: 'kg',
        ),
        if (progress != null) ProgressBar(value: progress),
        Text(meta, style: context.type.meta),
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
