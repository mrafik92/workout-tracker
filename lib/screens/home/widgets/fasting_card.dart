import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../../fasting/fasting_format.dart';

/// Today's "Fasting" section (fasting spec §6.1): a [CardSection] with the
/// streak as its trailing value, over one [AppCard] holding a small ring on
/// the left, the state in the middle and one [RoundAction] on the right.
///
/// | State | Ring | Text | Action |
/// |---|---|---|---|
/// | Fasting | elapsed / target, `accent` | "14:20", "of 16 h · ends 12:00" | stop |
/// | Target reached | full, `success` | "16:05", "Goal reached · keep going or end" | stop, done look |
/// | Eating | empty track | "Eating", "Next fast 20:00 · 2,600 kcal today" | play |
/// | Fast day | empty track, fast-day icon | "Fast day", "500 kcal today" | check |
///
/// Presentational: the state comes in, taps go out. The caller decides
/// whether the section shows at all (flag on and a schedule) and where.
class FastingCard extends StatelessWidget {
  const FastingCard({
    super.key,
    required this.state,
    required this.now,
    this.streak,
    this.todayKcal,
    this.todayFastDay,
    this.onOpen,
    this.onStart,
    this.onEnd,
    this.onToggleFastDay,
  });

  /// What fasting looks like now. [FastingOff] renders nothing.
  final FastingNow state;
  final DateTime now;

  /// The trailing value: "Streak 6" or "2 / 2 this week". Hidden when null
  /// or a day streak of 0.
  final FastingStreak? streak;

  /// Today's calorie target, when a weight plan exists. Shown while eating.
  final double? todayKcal;

  /// Today's fast day (planned or logged), if any: a day logged broken or
  /// skipped reads as eating, and says so.
  final ResolvedFastDay? todayFastDay;

  /// Tapping the card body (opens the Fasting screen).
  final VoidCallback? onOpen;

  /// The play action: starts the default protocol now.
  final VoidCallback? onStart;

  /// The stop action: opens the end sheet.
  final VoidCallback? onEnd;

  /// The check action on a fast day: logs it done, or broken once done.
  final VoidCallback? onToggleFastDay;

  /// The ring's diameter.
  static const double ringSize = 48;

  /// "Streak 6" / "2 / 2 this week", or null when there is nothing to show.
  static String? streakLabel(FastingStreak? streak) => switch (streak) {
    FastingDayStreak(:final days) when days > 0 => 'Streak $days',
    FastingWeeklyAdherence(:final done, :final planned) when planned > 0 =>
      '$done / $planned this week',
    _ => null,
  };

  /// The eating state's "next fast" text: "Next fast 20:00", "Next fast
  /// 20:00 tomorrow", or for a fast day (due at midnight) "Next fast day
  /// tomorrow".
  static String nextFastLabel(DateTime next, DateTime now) {
    if (next.hour == 0 && next.minute == 0) {
      return 'Next fast day ${relativeDay(next, now)}';
    }
    return 'Next fast ${timeAndDay(next, now)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s is FastingOff) return const SizedBox.shrink();
    final c = context.colors;
    final t = context.type;

    var progress = 0.0;
    var complete = false;
    IconData? ringIcon;
    late final String headline;
    String? detail;
    late final RoundAction action;

    switch (s) {
      case FastingActive():
        final reached = s.reachedTarget;
        progress = s.progress;
        complete = reached;
        headline = fastClock(s.elapsed);
        detail = reached
            ? 'Goal reached · keep going or end'
            : 'of ${fastTarget(s.target.inMinutes)} · '
                  'ends ${timeAndDay(s.endsAt, now)}';
        action = RoundAction(
          icon: Icons.stop_rounded,
          label: 'End fast',
          // Done is the kit's success look: green, with a check.
          state: reached ? RoundActionState.done : RoundActionState.active,
          onPressed: onEnd,
        );
      case FastingFastDay(:final type, :final kcal, :final log):
        final done = log?.status == FastDayStatus.done;
        progress = done ? 1 : 0;
        complete = done;
        ringIcon = Icons.no_meals_outlined;
        headline = 'Fast day';
        detail = type == FastDayType.timeRestricted
            ? 'Normal calories today'
            : '${fastDayKcalLabel(type, kcal)} today';
        action = RoundAction(
          icon: Icons.check_rounded,
          label: done ? 'Mark fast day as broken' : 'Log fast day as done',
          state: done ? RoundActionState.done : RoundActionState.idle,
          onPressed: onToggleFastDay,
        );
      case FastingEating(:final nextFastAt):
        headline = 'Eating';
        final fd = todayFastDay;
        final parts = [
          if (fd != null && !fd.isFasting && fd.status != null)
            'Fast day logged as '
                '${fastDayStatusLabel(fd.status!).toLowerCase()}'
          else if (nextFastAt != null)
            nextFastLabel(nextFastAt, now),
          if (todayKcal != null) '${kcal(todayKcal!)} kcal today',
        ];
        detail = parts.isEmpty ? null : parts.join(' · ');
        action = RoundAction(
          icon: Icons.play_arrow_rounded,
          label: 'Start fast',
          onPressed: onStart,
        );
      case FastingOff():
        return const SizedBox.shrink();
    }

    final label = streakLabel(streak);
    return CardSection(
      label: 'Fasting',
      trailing: label == null ? null : Text(label, style: t.meta),
      children: [
        AppCard(
          onTap: onOpen,
          child: Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  RingTimer(
                    progress: progress,
                    label: '',
                    size: ringSize,
                    complete: complete,
                  ),
                  if (ringIcon != null)
                    Icon(ringIcon, size: 20, color: c.textMuted),
                ],
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: complete
                          ? t.statSmall.copyWith(color: c.success)
                          : t.statSmall,
                      maxLines: 1,
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 2),
                      Text(detail, style: t.meta),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.md),
              action,
            ],
          ),
        ),
      ],
    );
  }
}
