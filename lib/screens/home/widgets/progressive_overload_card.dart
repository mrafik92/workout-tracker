import 'package:flutter/material.dart';
import '../../../providers/home_providers.dart';
import '../../../widgets/ui/ui.dart';

/// The progressive-overload half of Today's "This week" card
/// ([ThisWeekCard]): the share of this week's lifts that beat their
/// previous session as a large percentage, how they went (weight up, reps
/// up, held, dropped) as a [BreakdownBar] with a tappable [BreakdownLegend],
/// the change against week 1, and each week's strength as bars (week 1 is
/// the reference, so one workout already shows a column). Data in;
/// [summary] is null while it loads.
class ProgressiveOverloadBody extends StatelessWidget {
  const ProgressiveOverloadBody({
    super.key,
    required this.summary,
    this.onBucket,
  });

  final ProgressiveOverloadSummary? summary;

  /// Opens the lifts in one part of the breakdown.
  final ValueChanged<OverloadBucket>? onBucket;

  /// The breakdown's parts in order, zeros included (the bar and legend
  /// leave them out).
  static List<BreakdownPart> parts(
    ProgressiveOverloadSummary s,
    AppColors c, {
    ValueChanged<OverloadBucket>? onBucket,
  }) {
    VoidCallback? open(OverloadBucket b) =>
        onBucket == null ? null : () => onBucket(b);
    return [
      BreakdownPart(
        value: s.weightUpCount,
        label: 'weight up',
        color: c.success,
        onTap: open(OverloadBucket.weightUp),
      ),
      BreakdownPart(
        value: s.repsOrTimeUpCount,
        label: 'reps up',
        color: c.accent,
        onTap: open(OverloadBucket.repsOrTimeUp),
      ),
      BreakdownPart(
        value: s.heldCount,
        label: 'held',
        color: c.textFaint,
        textColor: c.textMuted,
        onTap: open(OverloadBucket.held),
      ),
      BreakdownPart(
        value: s.droppedCount,
        label: 'dropped',
        color: c.danger,
        onTap: open(OverloadBucket.dropped),
      ),
    ];
  }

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
        '${s.overloadRatePct}%',
        'progressed',
        '${s.progressedCount} of $total lifts beat their last session',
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
    final breakdownParts = s != null && total > 0
        ? parts(s, context.colors, onBucket: onBucket)
        : null;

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
            if (bars.isNotEmpty) ...[
              const SizedBox(width: AppSpace.md),
              SizedBox(
                width: (bars.length * 26 - 6).clamp(20, 120).toDouble(),
                child: WeekStrengthBars(bars: bars),
              ),
            ],
          ],
        ),
        if (breakdownParts != null) ...[
          const SizedBox(height: AppSpace.md),
          BreakdownBar(parts: breakdownParts),
          const SizedBox(height: AppSpace.xs),
          BreakdownLegend(parts: breakdownParts),
        ],
      ],
    );
  }
}

/// Each logged week's strength as a bar, against week 1: an index where
/// the baseline week is 100 and +12% is 112. The bars rise from just under
/// the lowest week, so a few percent reads as a clear step; a single week
/// is one full column. The latest week is bright, earlier ones dimmed.
class WeekStrengthBars extends StatelessWidget {
  const WeekStrengthBars({super.key, required this.bars});

  final List<({int week, double pctGain})> bars;

  @override
  Widget build(BuildContext context) {
    final index = [for (final b in bars) 100 + b.pctGain];
    final lowest = index.reduce((a, b) => a < b ? a : b);
    return MiniBars(
      values: index,
      floor: lowest * 0.9,
      dimmed: {for (var i = 0; i < bars.length - 1; i++) i},
      labels: [for (final b in bars) 'W${b.week}'],
      height: 52,
    );
  }
}
