import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/home_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../reports/progressive_overload_detail_screen.dart';

/// Train's progressive-overload card in "This week": how many of this
/// week's lifts beat their previous session, how (weight up, reps up, held,
/// dropped), the change against week 1, and each week's gain as bars. The
/// whole card opens the detail report with every lift.
class ProgressiveOverloadCard extends ConsumerWidget {
  const ProgressiveOverloadCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(progressiveOverloadProvider).valueOrNull;
    return AppCard(
      onTap: () => Navigator.of(
        context,
      ).push(glassRoute(const ProgressiveOverloadDetailScreen())),
      child: ProgressiveOverloadBody(summary: summary),
    );
  }
}

/// The card's content, data in. [summary] is null while it loads.
class ProgressiveOverloadBody extends StatelessWidget {
  const ProgressiveOverloadBody({super.key, required this.summary});

  final ProgressiveOverloadSummary? summary;

  /// "6 weight up · 2 reps up · 3 held · 2 dropped", leaving out zeros.
  static String breakdown(ProgressiveOverloadSummary s) => [
    if (s.weightUpCount > 0) '${s.weightUpCount} weight up',
    if (s.repsOrTimeUpCount > 0) '${s.repsOrTimeUpCount} reps up',
    if (s.heldCount > 0) '${s.heldCount} held',
    if (s.droppedCount > 0) '${s.droppedCount} dropped',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final s = summary;
    final total = s?.totalCompared ?? 0;
    final firstTime = s?.firstTimeCount ?? 0;
    final vsW1 = s?.vsWeek1Pct;

    final (String value, String? unit, String? caption) = switch (s) {
      null => ('—', null, null),
      _ when total > 0 => (
        '${s.progressedCount} / $total',
        'progressed',
        breakdown(s),
      ),
      // Lifts logged for the first time: nothing to compare them with yet.
      _ when firstTime > 0 => (
        '$firstTime',
        firstTime == 1 ? 'new lift' : 'new lifts',
        'Beat them next week to score progress',
      ),
      _ => ('0', 'lifts logged', 'Finish a session to track overload'),
    };

    final bars = s?.weekBars ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TileHeader(
          icon: Icons.trending_up_rounded,
          title: 'Progressive overload',
        ),
        const SizedBox(height: AppSpace.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: value, style: t.stat),
                        if (unit != null)
                          TextSpan(text: ' $unit', style: t.meta),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (caption != null) ...[
                    const SizedBox(height: 2),
                    Text(caption, style: t.meta, maxLines: 2),
                  ],
                  if (vsW1 != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Delta.of(vsW1, suffix: '% vs week 1'),
                  ],
                ],
              ),
            ),
            if (bars.length >= 2) ...[
              const SizedBox(width: AppSpace.md),
              SizedBox(
                width: (bars.length * 26 - 6).clamp(46, 120).toDouble(),
                child: MiniBars(
                  values: [for (final b in bars) b.pctGain],
                  dimmed: {for (var i = 0; i < bars.length - 1; i++) i},
                  labels: [for (final b in bars) 'W${b.week}'],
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
