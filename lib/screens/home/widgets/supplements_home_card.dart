import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../../providers/daily_tasks_providers.dart';
import '../../../providers/database_provider.dart';
import '../../../services/notification_service.dart';
import '../../../utils/task_icons.dart';
import '../../../utils/task_timing.dart';
import '../../../widgets/celebration_overlay.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../tasks/daily_tasks_screen.dart';

/// Today's "Supplements" section: today's enabled daily tasks as rows that
/// end in a round check ([RoundAction]), like the flash workout and
/// challenge rows. Tap a row (or its check) to mark it taken; tap its icon
/// (a tooltip says "Consistency") for the consistency sheet. "Take all"
/// sits top right by the count; once all are taken it gives way to
/// "Manage".
class SupplementsHomeCard extends ConsumerWidget {
  final List<DailyTask> tasks;
  const SupplementsHomeCard({super.key, required this.tasks});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completions = ref.watch(todayCompletionsProvider).valueOrNull ?? {};
    final takenCount = tasks.where((t) => completions.contains(t.id)).length;
    final total = tasks.length;
    final allDone = total > 0 && takenCount == total;

    Future<void> takeAll() async {
      final dao = ref.read(databaseProvider).dailyTasksDao;
      for (final t in tasks) {
        if (!completions.contains(t.id)) {
          await dao.setCompletion(t.id, true);
        }
      }
      if (context.mounted) showTaskDoneFlash(context);
    }

    return CardSection(
      label: 'Supplements',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$takenCount / $total', style: context.type.meta),
          const SizedBox(width: AppSpace.md),
          if (allDone)
            TextAction(
              label: 'Manage',
              onPressed: () => Navigator.of(
                context,
              ).push(glassRoute(const DailyTasksScreen())),
            )
          else
            TextAction(label: 'Take all', onPressed: takeAll),
        ],
      ),
      children: [_card(completions)],
    );
  }

  /// A row with its round action and padding, plus the hairline.
  static const double _rowExtent = RoundAction.size + 2 * 10 + 1;

  Widget _card(Set<int> completions) {
    // The rows of [AppCard.rows], in a box that shows four and scrolls
    // beyond that.
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: ListRowInset(
        horizontal: AppSpace.card,
        vertical: 10,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 4 * _rowExtent),
          child: SingleChildScrollView(
            physics: tasks.length > 4
                ? const BouncingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      indent: AppSpace.card,
                      endIndent: AppSpace.card,
                    ),
                  _SupplementRow(
                    task: tasks[i],
                    isDone: completions.contains(tasks[i].id),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SupplementRow extends ConsumerWidget {
  final DailyTask task;
  final bool isDone;

  const _SupplementRow({required this.task, required this.isDone});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(taskConsistencyStatsProvider(task.id)).valueOrNull;
    final subtitleParts = <String>[
      if (task.dose != null && task.dose!.trim().isNotEmpty) task.dose!.trim(),
      if (task.timing != null && task.timing!.trim().isNotEmpty)
        taskTimingLabel(task.timing!),
    ];
    if (stats != null) {
      subtitleParts.add('${stats.last7Count} / 7 this week');
    } else if (task.reminderHour != null && task.reminderMinute != null) {
      subtitleParts.add(
        NotificationService.formatReminderSchedule(
          task.reminderDays,
          task.reminderHour!,
          task.reminderMinute!,
        ),
      );
    }

    Future<void> toggle(bool next) async {
      await ref
          .read(databaseProvider)
          .dailyTasksDao
          .setCompletion(task.id, next);
      if (next && context.mounted) showTaskDoneFlash(context);
    }

    return ListRow(
      leading: Tooltip(
        message: 'Consistency',
        child: InkWell(
          onTap: () => showSupplementConsistencySheet(context, task),
          borderRadius: BorderRadius.circular(AppRadius.tile),
          child: IconTile(icon: resolveTaskIcon(task.iconName).icon),
        ),
      ),
      title: task.name,
      subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
      done: isDone,
      onTap: () => toggle(!isDone),
      trailing: RoundAction(
        icon: Icons.check_rounded,
        label: isDone ? 'Undo ${task.name}' : 'Take ${task.name}',
        state: isDone ? RoundActionState.done : RoundActionState.idle,
        onPressed: () => toggle(!isDone),
      ),
    );
  }
}

/// Opens a supplement's consistency sheet (streak, last 7 and 30 days, this
/// week's days to edit). [showManage] adds a "Manage" link to the
/// supplements screen; pass false when the sheet opens from that screen.
void showSupplementConsistencySheet(
  BuildContext context,
  DailyTask task, {
  bool showManage = true,
}) {
  showAppSheet<void>(
    context,
    builder: (_) =>
        _SupplementConsistencySheet(task: task, showManage: showManage),
  );
}

class _SupplementConsistencySheet extends ConsumerWidget {
  final DailyTask task;
  final bool showManage;
  const _SupplementConsistencySheet({
    required this.task,
    required this.showManage,
  });

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    final c = context.colors;
    final stats = ref.watch(taskConsistencyStatsProvider(task.id)).valueOrNull;

    final streak = stats?.streak ?? 0;
    final last7 = stats?.last7Count ?? 0;
    final last30 = stats?.last30Count ?? 0;
    final pct30 = ((last30 / 30.0) * 100).round().clamp(0, 100);
    final thisWeek = stats?.thisWeekDone ?? List.filled(7, false);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));

    final metaParts = <String>[
      if (task.dose != null && task.dose!.trim().isNotEmpty) task.dose!.trim(),
      if (task.timing != null && task.timing!.trim().isNotEmpty)
        taskTimingLabel(task.timing!),
    ];

    return AppSheet(
      title: task.name,
      trailing: showManage
          ? TextAction(
              label: 'Manage',
              onPressed: () {
                Navigator.pop(context);
                Navigator.of(
                  context,
                ).push(glassRoute(const DailyTasksScreen()));
              },
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (metaParts.isNotEmpty) ...[
            Text(metaParts.join(' · '), style: t.meta),
            const SizedBox(height: AppSpace.lg),
          ],
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  label: 'Streak',
                  value: '$streak',
                  unit: streak == 1 ? 'day' : 'days',
                  small: true,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'Last 7 days',
                  value: '$last7 / 7',
                  small: true,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: '30 days',
                  value: '$pct30',
                  unit: '%',
                  small: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          Row(
            children: [
              Expanded(child: Text('This week', style: t.meta)),
              Text('Tap a day to edit', style: t.meta),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (int i = 0; i < 7; i++)
                Builder(
                  builder: (context) {
                    final dayDate = monday.add(Duration(days: i));
                    final isFuture = dayDate.isAfter(today);
                    final isToday = dayDate == today;
                    final hit = thisWeek[i];
                    return Column(
                      children: [
                        Text(
                          _dayLetters[i],
                          style: isToday
                              ? t.meta.copyWith(
                                  color: c.text,
                                  fontWeight: FontWeight.w700,
                                )
                              : isFuture
                              ? t.meta.copyWith(color: c.textFaint)
                              : t.meta,
                        ),
                        const SizedBox(height: AppSpace.xs),
                        DoneToggle(
                          value: hit,
                          semanticLabel: 'Day ${i + 1}',
                          onChanged: isFuture
                              ? null
                              : (v) => ref
                                    .read(databaseProvider)
                                    .dailyTasksDao
                                    .setCompletionForDate(task.id, dayDate, v),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          Row(
            children: [
              Expanded(child: Text('30-day adherence', style: t.meta)),
              Text('$last30 / 30 days', style: t.meta.copyWith(color: c.text)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ProgressBar.complete(value: last30 / 30.0),
        ],
      ),
    );
  }
}
