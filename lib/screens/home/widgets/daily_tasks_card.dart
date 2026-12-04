import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/daily_tasks_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../tasks/daily_tasks_screen.dart';

/// A summary of today's supplements: how many are done, a completion bar
/// and the streak. Opens the daily tasks screen.
class DailyTasksCard extends ConsumerWidget {
  const DailyTasksCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(dailyTasksProvider).valueOrNull ?? [];
    final completions = ref.watch(todayCompletionsProvider).valueOrNull ?? {};
    final streak = ref.watch(dailyTaskStreakProvider).valueOrNull ?? 0;

    final enabledTasks = tasks.where((t) => t.isEnabled).toList();
    final total = enabledTasks.length;
    final done = enabledTasks.where((t) => completions.contains(t.id)).length;
    final allDone = total > 0 && done == total;
    final t = context.type;

    return AppCard(
      onTap: () =>
          Navigator.of(context).push(glassRoute(const DailyTasksScreen())),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.sm,
        children: [
          CardHeader(
            label: 'Supplements',
            value: streak > 0
                ? '$streak day${streak == 1 ? '' : 's'} streak'
                : null,
          ),
          if (total == 0)
            Text('No active supplements', style: t.meta)
          else ...[
            Text(
              allDone ? 'All done' : '$done of $total done',
              style: t.headline,
            ),
            ProgressBar.complete(value: done / total),
          ],
        ],
      ),
    );
  }
}
