import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../database/app_database.dart';
import '../../models/weight_goal_plan.dart';
import '../../providers/home_providers.dart';
import '../../providers/user_profile_provider.dart';
import '../../providers/weight_goal_providers.dart';
import '../../utils/fasting_calculations.dart';
import '../../utils/weight_goal_calculations.dart';
import '../../utils/weight_goal_ui.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import 'weight_goal_setup_screen.dart';
import 'widgets/weight_hub_cards.dart';
import 'widgets/weigh_in_sheet.dart';

/// Weight Hub (User Story 1 & 3): the current weight and how it moved with
/// the trend against the plan, where it stands against the goal, and the
/// log of weigh-ins — or an empty state prompting the user to set a goal
/// (FR-001 – FR-003, FR-014 – FR-021).
class WeightHubScreen extends ConsumerWidget {
  const WeightHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final plan = ref.watch(weightGoalPlanProvider);
    final missingAboutYou = WeightGoalPlan.isMissingAboutYou(
      ref.watch(userProfileProvider).valueOrNull,
    );
    void openSetup() =>
        Navigator.of(context).push(glassRoute(const WeightGoalSetupScreen()));

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: 'Weight goal',
            trailing: plan == null
                ? null
                : TextAction(
                    label: 'Edit goal',
                    large: true,
                    onPressed: openSetup,
                  ),
          ),
          Expanded(
            child: plan == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: missingAboutYou
                          ? const EmptyState(
                              icon: Icons.flag_outlined,
                              title: 'Finish your weight goal',
                              message:
                                  'Your goal is saved. Add your age and '
                                  'height to see your calorie target and '
                                  'progress.',
                            )
                          : const EmptyState(
                              icon: Icons.flag_outlined,
                              title: 'Set a weight goal',
                              message:
                                  'Get a personalized calorie target, macro '
                                  'split and a coach that keeps you on track.',
                            ),
                    ),
                  )
                : const _HubContent(),
          ),
          ColoredBox(
            color: c.background,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.sm,
                  AppSpace.gutter,
                  AppSpace.lg,
                ),
                child: plan == null
                    ? PrimaryButton(
                        label: missingAboutYou ? 'Add details' : 'Set goal',
                        onPressed: openSetup,
                      )
                    : PrimaryButton(
                        label: 'Log weight',
                        icon: Icons.add_rounded,
                        onPressed: () => showWeighInSheet(context, ref),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HubContent extends ConsumerWidget {
  const _HubContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(weightGoalPlanProvider)!;
    final progress = ref.watch(weightGoalProgressProvider);
    final weighIns = ref.watch(allBodyweightsProvider).valueOrNull ?? const [];
    final sorted = [...weighIns]..sort((a, b) => b.date.compareTo(a.date));
    final latest = sorted.isNotEmpty ? sorted.first : null;
    final higherIsBetter = higherWeightIsBetter(plan.goalDirection);

    // Fasted weigh-ins (fasting spec §5.2, §6.5). The context is null while
    // the fasting flag is off, so nothing below changes then.
    final fasting = ref.watch(weightGoalFastingContextProvider);
    final fastedLabels = <int, String>{};
    if (fasting != null) {
      for (final e in sorted) {
        final check = fasting.checkWeighIn(e);
        if (!check.fasted) continue;
        fastedLabels[e.id] = fastedWeighInLabel(
          check,
          auto: check.overridden
              ? FastingCalculations.checkWeighIn(
                  e.date,
                  fasting.spans,
                  fasting.days,
                  fasting.schedule,
                )
              : null,
        );
      }
    }

    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          AppSpace.xs,
          AppSpace.gutter,
          AppSpace.xl,
        ),
        children: [
          WeightTrendCard(
            weighIns: sorted,
            chartPoints: progress.chartPoints,
            higherIsBetter: higherIsBetter,
            fastedEntryIds: fastedLabels.keys.toSet(),
            fastDays: [
              if (fasting != null)
                for (final d in progress.fastDayMarkers) d.day,
            ],
          ),
          const SizedBox(height: AppSpace.cardGap),
          _GoalCard(plan: plan, progress: progress, latest: latest),
          const SizedBox(height: AppSpace.md),
          const GroupLabel('Log'),
          _LogCard(
            entries: sorted,
            higherIsBetter: higherIsBetter,
            fastedLabels: fastedLabels,
          ),
        ],
      ),
    );
  }
}

/// Where the user stands against the goal: start, goal and distance left,
/// a progress bar, the verdict in its meaning colour and the coach's line.
class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.plan, required this.progress, this.latest});

  final WeightGoalPlan plan;
  final WeightGoalProgress progress;
  final BodyweightEntry? latest;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final fraction = (progress.progressFraction ?? 0).clamp(0.0, 1.0);
    final weeksLeft = progress.weeksRemaining;
    final current = latest?.weightKg ?? plan.startWeightKg;
    final toGo = (plan.targetWeightKg - current).abs();

    final verdict = WeightVerdictText(progress.verdict);
    // Fasting (spec §6.5): today's target and the week's seven. Null while
    // the fasting flag is off or nothing is fasted.
    final week = progress.weekTargets;
    final todayTarget = progress.todayTarget;
    final fastingTargets = week == null || todayTarget == null
        ? null
        : FastingWeekTargets(today: todayTarget, week: week);

    if (plan.isMaintenance) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.sm,
          children: [
            CardHeader(label: 'Goal', trailing: verdict),
            StatBlock(
              label: 'Maintaining',
              value: plan.targetWeightKg.toStringAsFixed(1),
              unit: 'kg',
              small: true,
            ),
            ?fastingTargets,
            Text(progress.message, style: t.body),
          ],
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          CardHeader(label: 'Goal', trailing: verdict),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'Start',
                  value: plan.startWeightKg.toStringAsFixed(1),
                  unit: 'kg',
                ),
              ),
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'Goal',
                  value: plan.targetWeightKg.toStringAsFixed(1),
                  unit: 'kg',
                ),
              ),
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'To go',
                  value: toGo.toStringAsFixed(1),
                  unit: 'kg',
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.sm,
            children: [
              ProgressBar(value: fraction),
              Text(
                [
                  'By ${DateFormat('d MMM y').format(plan.targetDate)}',
                  if (weeksLeft != null)
                    '${weeksLeft.ceil()} ${weeksLeft.ceil() == 1 ? 'week' : 'weeks'} left'
                  else
                    'Log a weigh-in to see your progress',
                ].join(' · '),
                style: t.meta,
              ),
              if (progress.projectedGoalDate case final projected?)
                Text('At this pace: ${_shortDate(projected)}', style: t.meta),
            ],
          ),
          ?fastingTargets,
          Text(progress.message, style: t.body),
        ],
      ),
    );
  }
}

/// "14 Mar", with the year only when it is not this year.
String _shortDate(DateTime d) =>
    DateFormat(d.year == DateTime.now().year ? 'd MMM' : 'd MMM y').format(d);

/// Every weigh-in, newest first: date (and note), the change since the
/// previous one, the weight, and a delete action.
class _LogCard extends ConsumerWidget {
  const _LogCard({
    required this.entries,
    required this.higherIsBetter,
    this.fastedLabels = const {},
  });

  final List<BodyweightEntry> entries;
  final bool? higherIsBetter;

  /// "Fasted 22 h" by weigh-in id, for the fasted ones.
  final Map<int, String> fastedLabels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.monitor_weight_outlined,
          title: 'No weigh-ins logged yet',
          message: 'Log your weight to start the trend.',
        ),
      );
    }

    return AppCard.rows(
      children: [
        for (var i = 0; i < entries.length; i++)
          WeighInRow(
            entry: entries[i],
            previous: i + 1 < entries.length ? entries[i + 1] : null,
            higherIsBetter: higherIsBetter,
            fastedLabel: fastedLabels[entries[i].id],
            onDelete: () async {
              final confirmed = await showAppConfirm(
                context,
                title: 'Delete weigh-in?',
                message:
                    'Remove ${entries[i].weightKg.toStringAsFixed(1)} kg from '
                    '${DateFormat('EEE, d MMM').format(entries[i].date)}?',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (confirmed != true) return;
              await ref
                  .read(weightGoalActionsProvider)
                  .deleteWeighIn(entries[i].id);
            },
          ),
      ],
    );
  }
}
