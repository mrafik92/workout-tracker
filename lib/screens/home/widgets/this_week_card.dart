import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/weekly_pr_entry.dart';
import '../../../models/weight_goal_plan.dart';
import '../../../providers/home_providers.dart';
import '../../../providers/shell_providers.dart';
import '../../../providers/user_profile_provider.dart';
import '../../../providers/weight_goal_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../reports/progressive_overload_detail_screen.dart';
import '../../weight/weight_goal_setup_screen.dart';
import '../../weight/weight_hub_screen.dart';
import 'progressive_overload_card.dart';
import 'weight_goal_card.dart';

/// Today's "This week" card: progressive overload on top, bodyweight under
/// a hairline, and, when there are any, a gold-star row for this week's
/// personal records that opens them in Progress → Goals. Each part opens
/// its own detail.
class ThisWeekCard extends ConsumerWidget {
  const ThisWeekCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(progressiveOverloadProvider).valueOrNull;
    final vm = ref.watch(weightGoalHomeViewModelProvider);
    final plan = ref.watch(weightGoalPlanProvider);
    final missingAboutYou = WeightGoalPlan.isMissingAboutYou(
      ref.watch(userProfileProvider).valueOrNull,
    );
    final prs = ref.watch(weeklyPRsProvider).valueOrNull ?? const [];

    void push(Widget screen) => Navigator.of(context).push(glassRoute(screen));
    void openWeight() => push(
      vm.hasPlan ? const WeightHubScreen() : const WeightGoalSetupScreen(),
    );

    return ThisWeekCardView(
      overload: ProgressiveOverloadBody(
        summary: summary,
        onBucket: (bucket) =>
            push(ProgressiveOverloadDetailScreen(initialFilter: bucket)),
      ),
      onOverload: () => push(const ProgressiveOverloadDetailScreen()),
      bodyweight: WeightGoalBody(
        vm: vm,
        plan: plan,
        missingAboutYou: missingAboutYou,
        onSetUp: openWeight,
      ),
      onBodyweight: openWeight,
      prs: prs,
      onPrs: () => showProgressPage(ref, ProgressPage.goals),
    );
  }
}

/// The card, data in: two tappable parts and the PR link.
class ThisWeekCardView extends StatelessWidget {
  const ThisWeekCardView({
    super.key,
    required this.overload,
    required this.bodyweight,
    this.onOverload,
    this.onBodyweight,
    this.prs = const [],
    this.onPrs,
  });

  final Widget overload;
  final Widget bodyweight;
  final VoidCallback? onOverload;
  final VoidCallback? onBodyweight;
  final List<WeeklyPREntry> prs;
  final VoidCallback? onPrs;

  /// "Bench Press, Back Squat and 1 more".
  static String prNames(List<WeeklyPREntry> prs) {
    final names = [for (final p in prs) p.exerciseName];
    if (names.length <= 2) return names.join(' and ');
    return '${names.take(2).join(', ')} and ${names.length - 2} more';
  }

  @override
  Widget build(BuildContext context) {
    const hairline = Divider(indent: AppSpace.card, endIndent: AppSpace.card);
    final n = prs.length;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Part(onTap: onOverload, child: overload),
          hairline,
          _Part(onTap: onBodyweight, child: bodyweight),
          if (n > 0) ...[
            hairline,
            ListRowInset(
              horizontal: AppSpace.card,
              vertical: AppSpace.md,
              child: ListRow(
                leading: IconTile(
                  icon: Icons.star_rounded,
                  color: context.colors.gold,
                ),
                title: n == 1
                    ? '1 new personal record'
                    : '$n new personal records',
                subtitle: prNames(prs),
                onTap: onPrs,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One tappable part of the card, with the card's padding.
class _Part extends StatelessWidget {
  const _Part({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      highlightColor: c.pressedOverlay,
      splashColor: c.pressedOverlay,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.card),
        child: child,
      ),
    );
  }
}
