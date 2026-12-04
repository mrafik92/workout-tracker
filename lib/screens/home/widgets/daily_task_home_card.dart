import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../../providers/database_provider.dart';
import '../../../providers/daily_tasks_providers.dart';
import '../../../services/notification_service.dart';
import '../../../utils/task_icons.dart';
import '../../../widgets/celebration_overlay.dart';
import '../../../widgets/ui/ui.dart';

/// One daily task as a card: icon, name, reminder and last-7-days count,
/// and a [DoneToggle]. Tapping the toggle marks it done for today.
class DailyTaskHomeCard extends ConsumerWidget {
  final DailyTask task;
  const DailyTaskHomeCard({super.key, required this.task});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completions = ref.watch(todayCompletionsProvider).valueOrNull ?? {};
    final isDone = completions.contains(task.id);
    final days =
        ref.watch(taskLast7DaysProvider(task.id)).valueOrNull ??
        List.filled(7, false);
    final daysDone = days.where((d) => d).length;

    final subtitle = [
      if (task.reminderHour != null && task.reminderMinute != null)
        NotificationService.formatReminderSchedule(
          task.reminderDays,
          task.reminderHour!,
          task.reminderMinute!,
        ),
      '$daysDone / 7 this week',
    ].join(' · ');

    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.card,
        vertical: AppSpace.sm,
      ),
      child: ListRow(
        icon: resolveTaskIcon(task.iconName).icon,
        title: task.name,
        subtitle: subtitle,
        done: isDone,
        trailing: DoneToggle(
          value: isDone,
          semanticLabel: task.name,
          onChanged: (next) async {
            await ref
                .read(databaseProvider)
                .dailyTasksDao
                .setCompletion(task.id, next);
            if (next && context.mounted) showTaskDoneFlash(context);
          },
        ),
      ),
    );
  }
}
