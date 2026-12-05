import 'dart:async';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../providers/database_provider.dart';
import '../../providers/flash_workouts_providers.dart';
import '../../services/notification_service.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/session_route.dart';
import '../../widgets/reminder_schedule_picker.dart';
import '../../widgets/ui/ui.dart';
import '../log/active_session_screen.dart';
import '../settings/wod_exercise_setup_screen.dart';
import 'widgets/flash_workout_card.dart';
import '../../services/workout_progress_store.dart';

/// Hub → Flash workouts: short routines outside the program (mobility,
/// abs). One card per workout and "New flash workout" pinned at the bottom.
class FlashWorkoutsScreen extends ConsumerWidget {
  const FlashWorkoutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final flashAsync = ref.watch(flashWorkoutsProvider);

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader.pushed(title: 'Flash workouts'),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: flashAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text('Error: $e', style: context.type.meta)),
                data: (workouts) {
                  if (workouts.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpace.gutter,
                        ),
                        child: EmptyState(
                          icon: Icons.bolt_rounded,
                          title: 'No flash workouts yet',
                          message:
                              'Quick routines like mobility or abs, outside '
                              'your program',
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      AppSpace.xs,
                      AppSpace.gutter,
                      AppSpace.xl,
                    ),
                    itemCount: workouts.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpace.cardGap),
                    itemBuilder: (_, i) {
                      final wod = workouts[i];
                      return _FlashWorkoutTile(
                        key: ValueKey(wod.id),
                        wod: wod,
                        onEditExercises: () async {
                          await Navigator.of(context).push(
                            glassRoute(
                              WodExerciseSetupScreen(wodTemplateId: wod.id),
                            ),
                          );
                        },
                        onEditSettings: () =>
                            showFlashWorkoutDialog(context, ref, wod),
                        onDelete: () => _confirmDelete(context, ref, wod),
                      );
                    },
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
                  label: 'New flash workout',
                  icon: Icons.add_rounded,
                  onPressed: () => showFlashWorkoutDialog(context, ref, null),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    WodTemplate wod,
  ) async {
    final db = ref.read(databaseProvider);
    final sessions = await db.sessionsDao.getSessionsForWodTemplate(wod.id);
    if (!context.mounted) return;

    final hasHistory = sessions.isNotEmpty;
    final confirmed = await showAppConfirm(
      context,
      title: hasHistory ? 'Archive flash workout?' : 'Delete flash workout?',
      message: hasHistory
          ? 'Archive "${wod.name}"? Your ${sessions.length} logged '
                'session${sessions.length == 1 ? '' : 's'} will be preserved '
                'in History.'
          : 'Delete "${wod.name}"?',
      confirmLabel: hasHistory ? 'Archive' : 'Delete',
      destructive: true,
    );
    if (confirmed == true) {
      if (hasHistory) {
        await db.programsDao.archiveFlashWorkout(wod.id);
      } else {
        await db.programsDao.deleteWodTemplate(wod.id);
      }
      try {
        await WorkoutProgressStore.clear(wod.id);
      } catch (_) {}
      await NotificationService.cancelFlashWorkoutReminder(wod.id);
    }
  }
}

Future<void> showFlashWorkoutDialog(
  BuildContext context,
  WidgetRef ref,
  WodTemplate? existing, {
  bool openExercisesOnCreate = true,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final form = await showAppSheet<_FlashWorkoutFormData>(
    context,
    builder: (_) => _FlashWorkoutSheet(existing: existing),
  );
  if (form == null) return;

  final dao = ref.read(databaseProvider).programsDao;
  int? createdId;
  bool permitted = true;
  String? scheduleErr;

  if (form.reminderHour != null && form.reminderMinute != null) {
    permitted = await NotificationService.ensurePermissions();
  }

  if (existing == null) {
    final id = await dao.insertWodTemplate(
      WodTemplatesCompanion.insert(
        phaseId: const Value(null),
        wodNumber: 0,
        name: form.name,
        restSeconds: Value(form.restSeconds),
        setupSeconds: Value(form.setupSeconds),
        reminderDays: Value(form.reminderDays),
        reminderHour: Value(form.reminderHour),
        reminderMinute: Value(form.reminderMinute),
      ),
    );
    createdId = id;
    if (form.reminderHour != null && form.reminderMinute != null) {
      scheduleErr = await NotificationService.scheduleFlashWorkoutReminder(
        wodId: id,
        title: form.name,
        hour: form.reminderHour!,
        minute: form.reminderMinute!,
        daysMask: form.reminderDays,
      );
    }
  } else {
    await dao.updateFlashWorkoutFields(
      WodTemplatesCompanion(
        id: Value(existing.id),
        name: Value(form.name),
        restSeconds: Value(form.restSeconds),
        setupSeconds: Value(form.setupSeconds),
        reminderDays: Value(form.reminderDays),
        reminderHour: Value(form.reminderHour),
        reminderMinute: Value(form.reminderMinute),
      ),
    );
    await NotificationService.cancelFlashWorkoutReminder(existing.id);
    if (form.reminderHour != null && form.reminderMinute != null) {
      scheduleErr = await NotificationService.scheduleFlashWorkoutReminder(
        wodId: existing.id,
        title: form.name,
        hour: form.reminderHour!,
        minute: form.reminderMinute!,
        daysMask: form.reminderDays,
      );
    }
  }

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

  if (createdId != null && openExercisesOnCreate && context.mounted) {
    await Navigator.of(
      context,
    ).push(glassRoute(WodExerciseSetupScreen(wodTemplateId: createdId)));
  }
}

class _FlashWorkoutFormData {
  final String name;
  final int restSeconds;
  final int setupSeconds;
  final int? reminderDays;
  final int? reminderHour;
  final int? reminderMinute;

  const _FlashWorkoutFormData({
    required this.name,
    required this.restSeconds,
    required this.setupSeconds,
    required this.reminderDays,
    required this.reminderHour,
    required this.reminderMinute,
  });
}

/// "New flash workout" / "Edit flash workout": name, default rest, set-up
/// time and the reminder. Pops a [_FlashWorkoutFormData] on save.
class _FlashWorkoutSheet extends StatefulWidget {
  final WodTemplate? existing;
  const _FlashWorkoutSheet({required this.existing});

  @override
  State<_FlashWorkoutSheet> createState() => _FlashWorkoutSheetState();
}

class _FlashWorkoutSheetState extends State<_FlashWorkoutSheet> {
  late final TextEditingController _nameCtrl;
  bool _reminderEnabled = false;
  int _reminderHour = 8;
  int _reminderMinute = 30;
  int _reminderDays = 0x7F;
  int _restSeconds = 60;
  int _setupSeconds = 60;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final wod = widget.existing;
    _nameCtrl = TextEditingController(text: wod?.name ?? '');
    _reminderHour = wod?.reminderHour ?? 8;
    _reminderMinute = wod?.reminderMinute ?? 30;
    _reminderDays = wod?.reminderDays ?? 0x7F;
    _restSeconds = wod?.restSeconds ?? 60;
    _setupSeconds = wod?.setupSeconds ?? 60;
    if (wod?.reminderHour != null && wod?.reminderMinute != null) {
      _reminderEnabled = true;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    Navigator.pop(
      context,
      _FlashWorkoutFormData(
        name: name,
        restSeconds: _restSeconds,
        setupSeconds: _setupSeconds,
        reminderDays: _reminderEnabled ? _reminderDays : null,
        reminderHour: _reminderEnabled ? _reminderHour : null,
        reminderMinute: _reminderEnabled ? _reminderMinute : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _nameCtrl.text.trim().isNotEmpty;
    return AppSheet(
      title: _isEditing ? 'Edit flash workout' : 'New flash workout',
      primary: PrimaryButton(
        label: _isEditing ? 'Save' : 'Create and add exercises',
        onPressed: canSave ? _save : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          LabeledField(
            label: 'Name',
            child: TextField(
              controller: _nameCtrl,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              style: context.type.body,
              decoration: const InputDecoration(
                hintText: 'e.g. Daily mobility, 8-min abs',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          LabeledField(
            label: 'Default rest',
            child: ValueField(
              value: '$_restSeconds',
              unit: 's',
              semanticLabel: 'Default rest',
              onDecrement: _restSeconds > 15
                  ? () => setState(() => _restSeconds -= 15)
                  : null,
              onIncrement: _restSeconds < 300
                  ? () => setState(() => _restSeconds += 15)
                  : null,
            ),
          ),
          LabeledField(
            label: 'Set-up time',
            child: ValueField(
              // 0 turns the Set up stage off for this workout.
              value: _setupSeconds == 0 ? 'Off' : '$_setupSeconds',
              unit: _setupSeconds == 0 ? null : 's',
              semanticLabel: 'Set-up time',
              onDecrement: _setupSeconds > 0
                  ? () => setState(
                      () => _setupSeconds = (_setupSeconds - 15).clamp(0, 300),
                    )
                  : null,
              onIncrement: _setupSeconds < 300
                  ? () => setState(() => _setupSeconds += 15)
                  : null,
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

/// Reads one flash workout's facts and in-progress state and shows them as
/// a [FlashWorkoutCard].
class _FlashWorkoutTile extends ConsumerStatefulWidget {
  final WodTemplate wod;
  final VoidCallback onEditExercises;
  final VoidCallback onEditSettings;
  final VoidCallback onDelete;

  const _FlashWorkoutTile({
    super.key,
    required this.wod,
    required this.onEditExercises,
    required this.onEditSettings,
    required this.onDelete,
  });

  @override
  ConsumerState<_FlashWorkoutTile> createState() => _FlashWorkoutTileState();
}

class _FlashWorkoutTileState extends ConsumerState<_FlashWorkoutTile> {
  bool _inProgress = false;

  @override
  void initState() {
    super.initState();
    _checkProgress();
  }

  /// Whether this workout has a saved, unfinished session.
  Future<void> _checkProgress() async {
    try {
      final has = await WorkoutProgressStore.has(widget.wod.id);
      if (mounted && has != _inProgress) setState(() => _inProgress = has);
    } catch (_) {}
  }

  Future<void> _start() async {
    final wod = widget.wod;
    final result = ref.read(flashWorkoutResultProvider(wod.id)).valueOrNull;
    if (result == null || result.items.isEmpty) {
      widget.onEditExercises();
      return;
    }
    unawaited(HapticFeedback.mediumImpact());
    await Navigator.of(context).push(
      sessionRoute(
        ActiveSessionScreen(result: result),
        origin: globalRectOf(context),
      ),
    );
    await _checkProgress();
  }

  @override
  Widget build(BuildContext context) {
    final wod = widget.wod;
    final result = ref.watch(flashWorkoutResultProvider(wod.id)).valueOrNull;
    final consistency = ref
        .watch(flashWorkoutConsistencyProvider(wod.id))
        .valueOrNull;
    final days =
        ref.watch(flashWorkoutLast7DaysProvider(wod.id)).valueOrNull ??
        List.filled(7, false);

    return FlashWorkoutCard(
      name: wod.name,
      exerciseCount: result?.allExercises.length ?? 0,
      reminder: wod.reminderHour != null && wod.reminderMinute != null
          ? NotificationService.formatReminderSchedule(
              wod.reminderDays,
              wod.reminderHour!,
              wod.reminderMinute!,
            )
          : null,
      consistency: consistency,
      inProgress: _inProgress,
      doneToday: days.isNotEmpty && days.last,
      onTap: widget.onEditExercises,
      onStart: _start,
      onAction: (action) {
        switch (action) {
          case FlashWorkoutAction.exercises:
            widget.onEditExercises();
          case FlashWorkoutAction.settings:
            widget.onEditSettings();
          case FlashWorkoutAction.delete:
            widget.onDelete();
        }
      },
    );
  }
}
