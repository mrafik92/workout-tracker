import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../database/app_database.dart';
import '../../../providers/flash_workouts_providers.dart';
import '../../../services/notification_service.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../log/active_session_screen.dart';
import '../../settings/wod_exercise_setup_screen.dart';

/// Today's "Flash workouts" card: one [FlashWorkoutRow] per flash workout.
class FlashWorkoutsHomeCard extends StatelessWidget {
  const FlashWorkoutsHomeCard({super.key, required this.workouts});

  final List<WodTemplate> workouts;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(label: 'Flash workouts'),
          const SizedBox(height: AppSpace.xs),
          for (final w in workouts)
            FlashWorkoutRow(key: ValueKey(w.id), wod: w),
        ],
      ),
    );
  }
}

/// One flash workout: tap to start (or resume, or set up exercises when it
/// has none).
class FlashWorkoutRow extends ConsumerStatefulWidget {
  final WodTemplate wod;
  const FlashWorkoutRow({super.key, required this.wod});

  @override
  ConsumerState<FlashWorkoutRow> createState() => _FlashWorkoutRowState();
}

class _FlashWorkoutRowState extends ConsumerState<FlashWorkoutRow> {
  bool _hasProgress = false;

  String get _prefsKey => 'workout_progress_${widget.wod.id}';

  @override
  void initState() {
    super.initState();
    _checkProgress();
  }

  Future<void> _checkProgress() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _hasProgress = prefs.containsKey(_prefsKey));
    }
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
      ref.invalidate(flashWorkoutResultProvider(widget.wod.id));
      return;
    }
    HapticFeedback.mediumImpact();
    await Navigator.of(context).push(
      glassRoute(ActiveSessionScreen(result: result, autoResume: _hasProgress)),
    );
    ref.invalidate(flashWorkoutResultProvider(widget.wod.id));
    await _checkProgress();
  }

  @override
  Widget build(BuildContext context) {
    final days =
        ref.watch(flashWorkoutLast7DaysProvider(widget.wod.id)).valueOrNull ??
        List.filled(7, false);
    final isDoneToday = days.isNotEmpty && days.last;
    final daysDone = days.where((d) => d).length;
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
      if (daysDone > 0) '$daysDone of last 7 days',
    ];

    return ListRow(
      icon: isDoneToday && !_hasProgress
          ? Icons.check_rounded
          : Icons.bolt_rounded,
      iconActive: _hasProgress,
      title: widget.wod.name,
      subtitle: metaParts.join(' · '),
      done: isDoneToday && !_hasProgress,
      onTap: _startOrEdit,
      trailing: TextAction(
        label: _hasProgress ? 'Resume' : (isDoneToday ? 'Again' : 'Start'),
        onPressed: _startOrEdit,
      ),
    );
  }
}
