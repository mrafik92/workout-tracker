import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/weight_goal_plan.dart';
import '../../../providers/user_profile_provider.dart';
import '../../../providers/weight_goal_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../weight/weight_goal_setup_screen.dart';
import '../../weight/weight_hub_screen.dart';
import '../../weight/widgets/weight_hub_cards.dart';

/// Today's bodyweight tile in "This week" (FR-027 – FR-030): the latest
/// weight, the goal and the verdict, or a prompt to set a goal. Tapping
/// opens the Weight Hub (or the goal setup when no goal is set), where the
/// progress, the next weigh-in and the calories live.
class WeightGoalCard extends ConsumerWidget {
  const WeightGoalCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.watch(weightGoalHomeViewModelProvider);
    final plan = ref.watch(weightGoalPlanProvider);
    final missingAboutYou = WeightGoalPlan.isMissingAboutYou(
      ref.watch(userProfileProvider).valueOrNull,
    );

    return WeightGoalTile(
      vm: vm,
      plan: plan,
      missingAboutYou: missingAboutYou,
      onTap: () => Navigator.of(context).push(
        glassRoute(
          vm.hasPlan ? const WeightHubScreen() : const WeightGoalSetupScreen(),
        ),
      ),
    );
  }
}

/// The tile, data in.
class WeightGoalTile extends StatelessWidget {
  const WeightGoalTile({
    super.key,
    required this.vm,
    required this.plan,
    this.missingAboutYou = false,
    this.onTap,
  });

  final WeightGoalHomeViewModel vm;
  final WeightGoalPlan? plan;
  final bool missingAboutYou;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (!vm.hasPlan) {
      return StatTile(
        icon: Icons.monitor_weight_outlined,
        title: 'Bodyweight',
        value: '—',
        unit: 'kg',
        label: missingAboutYou
            ? 'Finish your weight goal'
            : 'Set a weight goal',
        onTap: onTap,
      );
    }
    final current = vm.latestWeightKg ?? vm.trendWeightKg;
    final p = plan;
    return StatTile(
      icon: Icons.monitor_weight_outlined,
      title: 'Bodyweight',
      value: current != null ? current.toStringAsFixed(1) : '—',
      unit: 'kg',
      label: p != null ? 'Goal ${_kg(p.targetWeightKg)} kg' : 'Latest weigh-in',
      status: WeightVerdictText(vm.verdict),
      onTap: onTap,
    );
  }
}

String _kg(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
