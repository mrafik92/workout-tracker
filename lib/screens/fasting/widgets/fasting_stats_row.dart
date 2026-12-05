import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';

/// The Fasting screen's stats (spec §6.2): two [TileRow]s of [StatTile]s,
/// streak and longest, then average and fasted vs fed.
///
/// [fastedVsFedTile] is the fourth tile's slot, filled by the training
/// context ticket (F7, spec §5.4). Until then it shows
/// [FastedVsFedPlaceholderTile].
class FastingStatsRow extends StatelessWidget {
  const FastingStatsRow({
    super.key,
    required this.streak,
    required this.stats,
    this.fastedVsFedTile,
  });

  final FastingStreak streak;
  final FastingStats stats;

  /// The fasted-vs-fed tile (F7). Null shows the placeholder.
  final Widget? fastedVsFedTile;

  @override
  Widget build(BuildContext context) {
    final streakTile = switch (streak) {
      FastingDayStreak(:final days) => StatTile(
        icon: Icons.local_fire_department_rounded,
        title: 'Streak',
        value: '$days',
        unit: days == 1 ? 'day' : 'days',
        label: 'Fasts in a row',
      ),
      FastingWeeklyAdherence(:final done, :final planned) => StatTile(
        icon: Icons.local_fire_department_rounded,
        title: 'Streak',
        value: '$done / $planned',
        label: 'Fast days this week',
      ),
    };
    final longest = stats.longest;
    final average = stats.average;
    final rate = stats.completionRate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.cardGap,
      children: [
        TileRow(
          start: streakTile,
          end: StatTile(
            icon: Icons.timer_outlined,
            title: 'Longest',
            value: longest == null ? '–' : fastClock(longest),
            unit: longest == null ? null : 'h',
            label: 'Longest fast',
          ),
        ),
        TileRow(
          start: StatTile(
            icon: Icons.av_timer_rounded,
            title: 'Average',
            value: average == null ? '–' : fastClock(average),
            unit: average == null ? null : 'h',
            label: rate == null
                ? 'No fasts in 30 days'
                : '${(rate * 100).round()} % reached goal',
          ),
          end: fastedVsFedTile ?? const FastedVsFedPlaceholderTile(),
        ),
      ],
    );
  }
}

/// The fasted-vs-fed tile before F7 fills it: the spec's "not enough"
/// state (§5.4), shortened to fit the tile's one label line; screen readers
/// get the full sentence.
class FastedVsFedPlaceholderTile extends StatelessWidget {
  const FastedVsFedPlaceholderTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Fasted vs fed. Not enough fasted sessions to compare yet.',
      excludeSemantics: true,
      child: const StatTile(
        icon: Icons.fitness_center_rounded,
        title: 'Fasted vs fed',
        value: '–',
        label: 'Not enough sessions yet',
      ),
    );
  }
}
