import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/home_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../reports/progressive_overload_detail_screen.dart';

/// Today's "Progressive overload" card: how many of this week's exercises
/// beat their previous session, with the weekly trend as mini bars. The whole
/// card opens the detail report.
class ProgressiveOverloadCard extends ConsumerWidget {
  const ProgressiveOverloadCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(progressiveOverloadProvider);

    return async.when(
      loading: () => const AppCard(child: SizedBox(height: 96)),
      error: (_, _) => const SizedBox.shrink(),
      data: (summary) => AppCard(
        onTap: () => Navigator.of(
          context,
        ).push(glassRoute(const ProgressiveOverloadDetailScreen())),
        child: ProgressiveOverloadBody(summary: summary),
      ),
    );
  }
}

/// The card's content, data in. Public so it can be tested on its own.
class ProgressiveOverloadBody extends StatelessWidget {
  const ProgressiveOverloadBody({super.key, required this.summary});

  final ProgressiveOverloadSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final total = summary.totalCompared;
    final vsW1 = summary.vsWeek1Pct;
    final firstTime = summary.firstTimeCount;

    final Widget? trailing = vsW1 != null
        ? Delta.of(vsW1, suffix: '% vs week 1')
        : null;
    final String? trailingValue = vsW1 == null && firstTime > 0
        ? 'Baseline week'
        : null;

    final Widget headline;
    if (total > 0) {
      headline = StatBlock(
        value: '${summary.progressedCount} / $total',
        unit: 'progressed',
        caption: [
          '${summary.weightUpCount} weight up',
          '${summary.repsOrTimeUpCount} reps up',
          '${summary.heldCount} held',
          if (summary.droppedCount > 0) '${summary.droppedCount} dropped',
        ].join(' · '),
      );
    } else {
      headline = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            firstTime > 0
                ? '$firstTime baseline exercise${firstTime == 1 ? '' : 's'} logged'
                : 'No workouts logged this week',
            style: t.headline,
          ),
          const SizedBox(height: 2),
          Text(
            firstTime > 0
                ? 'Next rotation scores your progress against these sets'
                : 'Finish a session to track weight and rep overload',
            style: t.meta,
          ),
        ],
      );
    }

    final bars = summary.weekBars;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.sm,
      children: [
        CardHeader(
          label: 'Progressive overload',
          trailing: trailing,
          value: trailingValue,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: headline),
            if (bars.length >= 2) ...[
              const SizedBox(width: AppSpace.md),
              SizedBox(
                width: (bars.length * 26 - 6).clamp(46, 120).toDouble(),
                child: MiniBars(
                  values: [for (final b in bars) b.pctGain],
                  dimmed: {for (var i = 0; i < bars.length - 1; i++) i},
                  height: 52,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
