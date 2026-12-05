import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../providers/flash_workouts_providers.dart';
import '../../../services/notification_service.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/session_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../flash/flash_workouts_screen.dart';
import '../../log/active_session_screen.dart';
import '../../settings/wod_exercise_setup_screen.dart';
import '../../../services/workout_progress_store.dart';

/// Today's "Flash workouts" section: a card with one [FlashWorkoutRow] per
/// flash workout, and "New" beside the label, as on Challenges. Empty: an
/// inline prompt to make one.
class FlashWorkoutsHomeCard extends ConsumerWidget {
  const FlashWorkoutsHomeCard({super.key, required this.workouts});

  final List<WodTemplate> workouts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void create() => showFlashWorkoutDialog(context, ref, null);
    return CardSection(
      label: 'Flash workouts',
      trailing: workouts.isEmpty
          ? null
          : TextAction(
              label: 'New',
              icon: Icons.add_rounded,
              onPressed: create,
            ),
      children: [
        if (workouts.isEmpty)
          AppCard(
            onTap: create,
            child: EmptyState.inline(
              icon: Icons.bolt_rounded,
              title: 'Make a flash workout',
              message: 'A short routine to start any day, like abs or grip',
              action: TextAction(label: 'New', onPressed: create),
            ),
          )
        else
          AppCard.rows(
            children: [
              for (final w in workouts)
                FlashWorkoutRow(key: ValueKey(w.id), wod: w),
            ],
          ),
      ],
    );
  }
}

/// One flash workout: its exercises and reminder, the last seven days as
/// [DayDots], and a round play button ([RoundAction]) that turns into a
/// green check once done today (tap it to go again). Tap the row or the
/// button to start, resume, or set up exercises when it has none.
class FlashWorkoutRow extends ConsumerStatefulWidget {
  final WodTemplate wod;
  const FlashWorkoutRow({super.key, required this.wod});

  @override
  ConsumerState<FlashWorkoutRow> createState() => _FlashWorkoutRowState();
}

class _FlashWorkoutRowState extends ConsumerState<FlashWorkoutRow> {
  bool _hasProgress = false;

  @override
  void initState() {
    super.initState();
    _checkProgress();
  }

  Future<void> _checkProgress() async {
    final has = await WorkoutProgressStore.has(widget.wod.id);
    if (mounted) setState(() => _hasProgress = has);
  }

  Future<void> _startOrEdit() async {
    final result = await ref.read(
      flashWorkoutResultProvider(widget.wod.id).future,
    );
    if (!mounted) return;
    if (result == null || result.items.isEmpty) {
      await Navigator.of(
        context,
      ).push(glassRoute(WodExerciseSetupScreen(wodTemplateId: widget.wod.id)));
      return;
    }
    unawaited(HapticFeedback.mediumImpact());
    await Navigator.of(context).push(
      sessionRoute(
        ActiveSessionScreen(result: result, autoResume: _hasProgress),
        origin: globalRectOf(context),
      ),
    );
    await _checkProgress();
  }

  @override
  Widget build(BuildContext context) {
    final days =
        ref.watch(flashWorkoutLast7DaysProvider(widget.wod.id)).valueOrNull ??
        List.filled(7, false);
    final isDoneToday = days.isNotEmpty && days.last;
    final result = ref
        .watch(flashWorkoutResultProvider(widget.wod.id))
        .valueOrNull;
    final exerciseCount = result?.allExercises.length ?? 0;

    final metaParts = <String>[
      if (_hasProgress) 'In progress',
      if (exerciseCount > 0)
        '$exerciseCount exercise${exerciseCount == 1 ? '' : 's'}'
      else
        'Tap to add exercises',
      if (widget.wod.reminderHour != null && widget.wod.reminderMinute != null)
        NotificationService.formatReminderSchedule(
          widget.wod.reminderDays,
          widget.wod.reminderHour!,
          widget.wod.reminderMinute!,
        ),
    ];

    final name = widget.wod.name;
    return ListRow(
      icon: Icons.bolt_rounded,
      title: name,
      subtitle: metaParts.join(' · '),
      below: days.length == 7 ? DayDots(days: days) : null,
      onTap: _startOrEdit,
      trailing: RoundAction(
        icon: Icons.play_arrow_rounded,
        label: _hasProgress
            ? 'Resume $name'
            : (isDoneToday ? 'Do $name again' : 'Start $name'),
        state: _hasProgress
            ? RoundActionState.active
            : (isDoneToday ? RoundActionState.done : RoundActionState.idle),
        onPressed: _startOrEdit,
      ),
    );
  }
}
