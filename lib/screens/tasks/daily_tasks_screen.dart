import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../providers/daily_tasks_providers.dart';
import '../../providers/database_provider.dart';
import '../../services/notification_service.dart';
import '../../utils/task_icons.dart';
import '../../utils/task_timing.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/reminder_schedule_picker.dart';
import '../../widgets/ui/ui.dart';
import '../home/widgets/supplements_home_card.dart'
    show showSupplementConsistencySheet;

// ─── Screen ────────────────────────────────────────────────────────────────────

/// Hub → Supplements (and "Manage" on Today's supplements card): every daily
/// task, active ones first, then paused ones. A sibling of Today's card: the
/// same row (icon tile, name, one muted line, done toggle) and the same
/// "N / 7 this week" wording. Tap the icon for the consistency sheet; the
/// "more" button edits, pauses or deletes.
class DailyTasksScreen extends ConsumerWidget {
  const DailyTasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final tasksAsync = ref.watch(dailyTasksProvider);
    final completionsAsync = ref.watch(todayCompletionsProvider);

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader.pushed(title: 'Supplements'),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: tasksAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text('Error: $e', style: context.type.meta)),
                data: (tasks) {
                  if (tasks.isEmpty) {
                    return const Center(
                      child: EmptyState(
                        icon: Icons.medication_outlined,
                        title: 'No supplements yet',
                        message:
                            'Tap "Add supplement" to build your daily stack.',
                      ),
                    );
                  }

                  final completions = completionsAsync.valueOrNull ?? {};
                  final activeTasks = tasks.where((t) => t.isEnabled).toList();
                  final pausedTasks = tasks.where((t) => !t.isEnabled).toList();

                  _TaskRow row(DailyTask task) => _TaskRow(
                    task: task,
                    isCompleted:
                        task.isEnabled && completions.contains(task.id),
                    onToggle: (val) async {
                      await ref
                          .read(databaseProvider)
                          .dailyTasksDao
                          .setCompletion(task.id, val);
                      if (val && context.mounted) {
                        showTaskDoneFlash(context);
                      }
                    },
                    onEdit: () => _showTaskSheet(context, task),
                    onToggleEnabled: () => _toggleEnabled(context, ref, task),
                    onDelete: () => _confirmDelete(context, ref, task),
                  );

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      AppSpace.xs,
                      AppSpace.gutter,
                      AppSpace.xl,
                    ),
                    children: [
                      if (activeTasks.isNotEmpty) ...[
                        const GroupLabel('Today'),
                        AppCard.rows(
                          children: [for (final t in activeTasks) row(t)],
                        ),
                      ],
                      if (pausedTasks.isNotEmpty) ...[
                        if (activeTasks.isNotEmpty)
                          const SizedBox(height: AppSpace.cardGap),
                        const GroupLabel('Paused'),
                        AppCard.rows(
                          children: [for (final t in pausedTasks) row(t)],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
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
                child: PrimaryButton(
                  label: 'Add supplement',
                  icon: Icons.add_rounded,
                  onPressed: () => _showTaskSheet(context, null),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleEnabled(
    BuildContext context,
    WidgetRef ref,
    DailyTask task,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final dao = ref.read(databaseProvider).dailyTasksDao;
    final nowEnabled = !task.isEnabled;
    await dao.updateTask(
      DailyTasksCompanion(id: Value(task.id), isEnabled: Value(nowEnabled)),
    );
    if (!nowEnabled) {
      await NotificationService.cancelSupplementReminder(task.id);
    } else if (task.reminderHour != null && task.reminderMinute != null) {
      final permitted = await NotificationService.ensurePermissions();
      final err = await NotificationService.scheduleSupplementReminder(
        taskId: task.id,
        title: task.name,
        hour: task.reminderHour!,
        minute: task.reminderMinute!,
        daysMask: task.reminderDays,
        body: NotificationService.formatSupplementReminderBody(
          dose: task.dose,
          timing: task.timing,
        ),
      );
      if (!permitted) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(
              'Notifications are disabled in system settings — enable them to receive reminders.',
            ),
          ),
        );
      } else if (err != null) {
        messenger?.showSnackBar(
          SnackBar(content: Text('Could not schedule reminder: $err')),
        );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    DailyTask task,
  ) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete supplement?',
      message: '"${task.name}" and its reminders will be removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed == true) {
      await NotificationService.cancelSupplementReminder(task.id);
      await ref.read(databaseProvider).dailyTasksDao.deleteTask(task.id);
      ref.invalidate(dailyTasksProvider);
    }
  }

  Future<void> _showTaskSheet(BuildContext context, DailyTask? task) async {
    await showAppSheet<void>(
      context,
      builder: (_) => _TaskSheet(existingTask: task),
    );
  }
}

// ─── Add / edit sheet (own ConsumerStatefulWidget — avoids stale-context crashes)

class _TaskSheet extends ConsumerStatefulWidget {
  final DailyTask? existingTask;
  const _TaskSheet({required this.existingTask});

  @override
  ConsumerState<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends ConsumerState<_TaskSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _doseCtrl;
  String? _selectedTiming;
  bool _reminderEnabled = false;
  int _reminderHour = 8;
  int _reminderMinute = 30;
  int _reminderDays = 0x7F;

  static const _timings = [
    'Morning',
    'Midday',
    'Pre-Workout',
    'Post-Workout',
    'Evening',
  ];

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final task = widget.existingTask;
    _nameCtrl = TextEditingController(text: task?.name ?? '');
    _doseCtrl = TextEditingController(text: task?.dose ?? '');
    _selectedTiming = task?.timing;
    _reminderHour = task?.reminderHour ?? 8;
    _reminderMinute = task?.reminderMinute ?? 30;
    _reminderDays = task?.reminderDays ?? 0x7F;
    if (task?.reminderHour != null && task?.reminderMinute != null) {
      _reminderEnabled = true;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _doseCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final dose = _doseCtrl.text.trim().isEmpty ? null : _doseCtrl.text.trim();

    final int? hour = _reminderEnabled ? _reminderHour : null;
    final int? minute = _reminderEnabled ? _reminderMinute : null;
    final int? days = _reminderEnabled ? _reminderDays : null;

    final dao = ref.read(databaseProvider).dailyTasksDao;
    final messenger = ScaffoldMessenger.maybeOf(context);
    bool permitted = true;
    String? scheduleErr;

    if (hour != null && minute != null) {
      permitted = await NotificationService.ensurePermissions();
    }

    final reminderBody = NotificationService.formatSupplementReminderBody(
      dose: dose,
      timing: _selectedTiming,
    );

    if (!_isEditing) {
      final id = await dao.insertTask(
        DailyTasksCompanion.insert(
          name: name,
          dose: Value(dose),
          timing: Value(_selectedTiming),
          reminderHour: Value(hour),
          reminderMinute: Value(minute),
          reminderDays: Value(days),
        ),
      );
      ref.invalidate(dailyTasksProvider);
      if (hour != null && minute != null) {
        scheduleErr = await NotificationService.scheduleSupplementReminder(
          taskId: id,
          title: name,
          hour: hour,
          minute: minute,
          daysMask: days,
          body: reminderBody,
        );
      }
    } else {
      final task = widget.existingTask!;
      await dao.updateTask(
        DailyTasksCompanion(
          id: Value(task.id),
          name: Value(name),
          dose: Value(dose),
          timing: Value(_selectedTiming),
          reminderHour: Value(hour),
          reminderMinute: Value(minute),
          reminderDays: Value(days),
        ),
      );
      ref.invalidate(dailyTasksProvider);
      await NotificationService.cancelSupplementReminder(task.id);
      if (hour != null && minute != null && task.isEnabled) {
        scheduleErr = await NotificationService.scheduleSupplementReminder(
          taskId: task.id,
          title: name,
          hour: hour,
          minute: minute,
          daysMask: days,
          body: reminderBody,
        );
      }
    }

    if (!mounted) return;

    Navigator.pop(context);
    if (!permitted) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are disabled in system settings — enable them to receive reminders.',
          ),
        ),
      );
    } else if (scheduleErr != null) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not schedule reminder: $scheduleErr')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final canSave = _nameCtrl.text.trim().isNotEmpty;

    return AppSheet(
      title: _isEditing ? 'Edit supplement' : 'Add supplement',
      primary: PrimaryButton(label: 'Save', onPressed: canSave ? _save : null),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          LabeledField(
            label: 'Name',
            child: TextField(
              controller: _nameCtrl,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              style: t.body,
              decoration: const InputDecoration(
                hintText: 'e.g. Creatine Monohydrate',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          LabeledField(
            label: 'Dose',
            hint: 'optional',
            child: TextField(
              controller: _doseCtrl,
              style: t.body,
              decoration: const InputDecoration(
                hintText: 'e.g. 5g, 2 caps, 2000 IU',
              ),
            ),
          ),
          LabeledField(
            label: 'Timing',
            child: Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final timing in _timings)
                  Choice(
                    label: taskTimingLabel(timing),
                    selected: _selectedTiming == timing,
                    onSelected: (sel) =>
                        setState(() => _selectedTiming = sel ? timing : null),
                  ),
              ],
            ),
          ),
          ReminderSchedulePicker(
            enabled: _reminderEnabled,
            onEnabledChanged: (v) => setState(() => _reminderEnabled = v),
            hour: _reminderHour,
            minute: _reminderMinute,
            onTimeChanged: (h, m) => setState(() {
              _reminderHour = h;
              _reminderMinute = m;
            }),
            daysMask: _reminderDays,
            onDaysChanged: (mask) => setState(() => _reminderDays = mask),
          ),
        ],
      ),
    );
  }
}

// ─── Task row ──────────────────────────────────────────────────────────────────

class _TaskRow extends ConsumerWidget {
  final DailyTask task;
  final bool isCompleted;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onToggleEnabled;
  final VoidCallback onDelete;

  const _TaskRow({
    required this.task,
    required this.isCompleted,
    required this.onToggle,
    required this.onEdit,
    required this.onToggleEnabled,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final stats = ref.watch(taskConsistencyStatsProvider(task.id)).valueOrNull;

    final parts = <String>[
      if (!task.isEnabled) 'Paused',
      if (task.dose != null && task.dose!.trim().isNotEmpty) task.dose!.trim(),
      if (task.reminderHour != null && task.reminderMinute != null)
        NotificationService.formatReminderSchedule(
          task.reminderDays,
          task.reminderHour!,
          task.reminderMinute!,
        ),
      if (task.isEnabled && stats != null) '${stats.last7Count} / 7 this week',
    ];

    return ListRow(
      leading: Tooltip(
        message: 'Consistency',
        child: InkWell(
          onTap: () =>
              showSupplementConsistencySheet(context, task, showManage: false),
          borderRadius: BorderRadius.circular(AppRadius.tile),
          child: IconTile(icon: resolveTaskIcon(task.iconName).icon),
        ),
      ),
      title: task.name,
      subtitle: parts.isEmpty ? null : parts.join(' · '),
      done: isCompleted || !task.isEnabled,
      onTap: task.isEnabled ? () => onToggle(!isCompleted) : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.isEnabled)
            DoneToggle(
              value: isCompleted,
              semanticLabel: task.name,
              onChanged: onToggle,
            ),
          PopupMenuButton<_Action>(
            tooltip: 'Supplement actions',
            child: SizedBox.square(
              dimension: 40,
              child: Icon(Icons.more_horiz, size: 20, color: c.textMuted),
            ),
            onSelected: (action) {
              switch (action) {
                case _Action.edit:
                  onEdit();
                case _Action.toggleEnabled:
                  onToggleEnabled();
                case _Action.delete:
                  onDelete();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: _Action.edit, child: Text('Edit')),
              PopupMenuItem(
                value: _Action.toggleEnabled,
                child: Text(task.isEnabled ? 'Pause' : 'Resume'),
              ),
              PopupMenuItem(
                value: _Action.delete,
                child: Text(
                  'Delete',
                  style: context.type.body.copyWith(color: c.danger),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Action { edit, toggleEnabled, delete }
