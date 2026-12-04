import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// What the "more" menu of a [FlashWorkoutCard] can do.
enum FlashWorkoutAction { exercises, settings, delete }

/// One flash workout on the Flash workouts screen: its name, a muted line of
/// facts ("5 exercises · Mon, Thu at 07:00 · 3/30 days") and a Start button.
///
/// The state shows once: an in-progress workout gets the accent tile, an
/// "In progress" lead in its meta line and a "Resume" button; one done today
/// gets the green "Done today" badge. Tapping the card edits the exercises;
/// the "more" menu holds exercises, name & reminder, and delete.
class FlashWorkoutCard extends StatelessWidget {
  const FlashWorkoutCard({
    super.key,
    required this.name,
    required this.exerciseCount,
    required this.reminder,
    required this.consistency,
    required this.inProgress,
    required this.doneToday,
    required this.onTap,
    required this.onStart,
    required this.onAction,
  });

  final String name;
  final int exerciseCount;

  /// The reminder schedule as text ("Daily at 08:30"), or null.
  final String? reminder;

  /// Days done out of the window ("3/30 days"), or null while loading.
  final (int, int)? consistency;

  /// A saved, unfinished session exists for this workout.
  final bool inProgress;
  final bool doneToday;

  /// Card tap: edit the exercises.
  final VoidCallback onTap;

  /// Start (or resume) the workout; with no exercises, set them up.
  final VoidCallback onStart;
  final ValueChanged<FlashWorkoutAction> onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = <String>[
      if (inProgress) 'In progress',
      '$exerciseCount exercise${exerciseCount == 1 ? '' : 's'}',
      ?reminder,
      if (consistency case (final done, final outOf)) '$done/$outOf days',
    ].join(' · ');

    final String startLabel;
    final IconData startIcon;
    if (exerciseCount == 0) {
      startLabel = 'Add exercises';
      startIcon = Icons.add_rounded;
    } else if (inProgress) {
      startLabel = 'Resume';
      startIcon = Icons.play_arrow_rounded;
    } else {
      startLabel = 'Start';
      startIcon = Icons.play_arrow_rounded;
    }

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          ListRow(
            icon: doneToday && !inProgress
                ? Icons.check_rounded
                : Icons.bolt_rounded,
            iconActive: inProgress,
            title: name,
            subtitle: meta,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (doneToday && !inProgress)
                  const StatusBadge(
                    label: 'Done today',
                    tone: BadgeTone.success,
                  ),
                PopupMenuButton<FlashWorkoutAction>(
                  tooltip: 'Flash workout actions',
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: FlashWorkoutAction.exercises,
                      child: Text('Edit exercises'),
                    ),
                    const PopupMenuItem(
                      value: FlashWorkoutAction.settings,
                      child: Text('Name & reminder'),
                    ),
                    PopupMenuItem(
                      value: FlashWorkoutAction.delete,
                      child: Text(
                        'Delete',
                        style: context.type.body.copyWith(color: c.danger),
                      ),
                    ),
                  ],
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(Icons.more_horiz, size: 20, color: c.textMuted),
                  ),
                ),
              ],
            ),
          ),
          SecondaryButton(
            label: startLabel,
            icon: startIcon,
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}
