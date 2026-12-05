import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';

/// The Fasting screen's hero (spec §6.2): the large ring, the state line,
/// the start and end times (tap to edit) and the screen's one primary
/// button, "Start fast" or "End fast".
///
/// Presentational: [state] and the times come in, taps go out.
class FastingHeroCard extends StatelessWidget {
  const FastingHeroCard({
    super.key,
    required this.state,
    required this.now,
    this.lastFast,
    this.defaultTargetMinutes,
    this.todayKcal,
    this.todayFastDay,
    required this.onStart,
    required this.onEnd,
    this.onEditFast,
    this.onToggleFastDay,
  });

  final FastingNow state;
  final DateTime now;

  /// The most recent finished fast, for the eating state's "Last fast"
  /// line.
  final FastSpan? lastFast;

  /// The target "Start fast" will use.
  final int? defaultTargetMinutes;

  /// Today's calorie target, when a weight plan exists.
  final double? todayKcal;

  /// Today's fast day (planned or logged), if any. A day logged broken or
  /// skipped shows as eating, with a way back to done.
  final ResolvedFastDay? todayFastDay;

  final VoidCallback onStart;
  final VoidCallback onEnd;

  /// Opens the edit sheet for a fast (the running one, or [lastFast]).
  final ValueChanged<FastSpan>? onEditFast;

  /// Logs today's fast day as broken (while it is fasted), or back to done
  /// (once logged broken or skipped).
  final VoidCallback? onToggleFastDay;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final s = state;

    late final double progress;
    late final String ringLabel;
    String? ringCaption;
    var complete = false;
    late final String headline;
    String? detail;
    Widget? timesAction;
    final Widget primary;

    switch (s) {
      case FastingActive():
        final reached = s.reachedTarget;
        progress = s.progress;
        complete = reached;
        ringLabel = fastClock(s.elapsed);
        ringCaption = 'of ${fastTarget(s.target.inMinutes)}';
        headline = reached ? 'Goal reached' : 'Fasting';
        detail = reached
            ? 'Keep going or end it'
            : '${fastLength(s.target - s.elapsed)} to go';
        timesAction = TextAction(
          label:
              'Started ${timeAndDay(s.span.startedAt, now)} · '
              'ends ${timeAndDay(s.endsAt, now)}',
          onPressed: onEditFast == null ? null : () => onEditFast!(s.span),
        );
        primary = PrimaryButton(
          label: 'End fast',
          icon: Icons.stop_rounded,
          onPressed: onEnd,
        );
      case FastingFastDay(:final type, :final kcal, :final log)
          when type.reducesCalories:
        progress = 0;
        ringLabel = '${kcal ?? 0}';
        ringCaption = 'kcal';
        headline = 'Fast day';
        detail = log?.status == FastDayStatus.done
            ? '${fastDayTypeLabel(type)} · logged as done'
            : '${fastDayTypeLabel(type)} · ${fastDayKcalLabel(type, kcal)} today';
        timesAction = TextAction(
          label: 'I broke it',
          onPressed: onToggleFastDay,
        );
        primary = _startButton();
      default:
        final fastDay = s is FastingFastDay ? s : null;
        final last = lastFast;
        progress = 0;
        if (last?.endedAt case final ended?) {
          ringLabel = fastClock(now.difference(ended));
          ringCaption = 'eating';
        } else {
          ringLabel = fastTarget(defaultTargetMinutes ?? 16 * 60);
          ringCaption = 'goal';
        }
        if (fastDay != null) {
          headline = 'Fast day';
          detail = '${fastDayTypeLabel(fastDay.type)} · normal calories';
          timesAction = TextAction(
            label: 'I broke it',
            onPressed: onToggleFastDay,
          );
        } else if (todayFastDay case final fd? when !fd.isFasting) {
          headline = 'Eating';
          detail =
              'Fast day logged as '
              '${fastDayStatusLabel(fd.status!).toLowerCase()}';
          timesAction = TextAction(
            label: 'Mark as done',
            onPressed: onToggleFastDay,
          );
        } else {
          headline = 'Eating';
          final next = s is FastingEating ? s.nextFastAt : null;
          final parts = [
            if (next != null) 'Next fast ${timeAndDay(next, now)}',
            if (todayKcal != null) '${kcal(todayKcal!)} kcal today',
          ];
          detail = parts.isEmpty ? null : parts.join(' · ');
          if (last != null && last.endedAt != null) {
            timesAction = TextAction(
              label:
                  'Last fast ended ${timeAndDay(last.endedAt!, now)} · '
                  '${fastLength(last.durationAt(now))}',
              onPressed: onEditFast == null ? null : () => onEditFast!(last),
            );
          }
        }
        primary = _startButton();
    }

    return AppCard.hero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: AppMotion.of(context, AppMotion.settle),
              curve: AppMotion.weight,
              builder: (context, p, _) => RingTimer.large(
                progress: p,
                label: ringLabel,
                caption: ringCaption,
                complete: complete,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Text(
            headline,
            textAlign: TextAlign.center,
            style: complete ? t.title.copyWith(color: c.success) : t.title,
          ),
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(detail, textAlign: TextAlign.center, style: t.meta),
          ],
          if (timesAction != null) Center(child: timesAction),
          const SizedBox(height: AppSpace.md),
          primary,
        ],
      ),
    );
  }

  Widget _startButton() => PrimaryButton(
    label: 'Start fast',
    icon: Icons.play_arrow_rounded,
    onPressed: onStart,
  );
}
