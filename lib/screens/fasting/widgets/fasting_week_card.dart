import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';

/// "This week" on the Fasting screen (spec §6.2): [DayDots] for the last
/// seven days (today last, `success` when a fast reached its target or a
/// fast day was done) and, when a weight plan exists, the plan week's seven
/// calorie targets (§5.1), Monday to Sunday, today in `text`.
class FastingWeekCard extends StatelessWidget {
  const FastingWeekCard({
    super.key,
    required this.lastSevenDays,
    required this.now,
    this.targets,
  }) : assert(lastSevenDays.length == 7);

  /// Seven flags, today last.
  final List<bool> lastSevenDays;
  final DateTime now;

  /// The plan week's targets, Monday first; null without a weight plan.
  final List<DayTarget>? targets;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final done = lastSevenDays.where((d) => d).length;
    final week = targets;
    final today = fastingDateOnly(now);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(label: 'This week', value: '$done of 7 days'),
          const SizedBox(height: AppSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: DayDots(days: lastSevenDays, today: now),
          ),
          if (week != null && week.length == 7) ...[
            const SizedBox(height: AppSpace.lg),
            Text('Calories', style: t.meta),
            const SizedBox(height: AppSpace.xs),
            Semantics(
              container: true,
              label: 'Calorie targets this week',
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            _letters[i],
                            style: week[i].day == today
                                ? t.axis.copyWith(color: c.text)
                                : t.axis,
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              kcal(week[i].kcal),
                              maxLines: 1,
                              style: t.meta.copyWith(
                                color: week[i].day == today
                                    ? c.text
                                    : c.textMuted,
                                fontWeight: week[i].day == today
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
