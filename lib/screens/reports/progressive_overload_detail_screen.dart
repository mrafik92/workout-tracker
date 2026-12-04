import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/home_providers.dart';
import '../../widgets/ui/ui.dart';

/// The detail behind Today's "Progressive overload" card: the share of this
/// week's exercises that beat their previous rotation, filters by outcome,
/// and one row per exercise with its change.
class ProgressiveOverloadDetailScreen extends ConsumerStatefulWidget {
  final OverloadBucket? initialFilter;
  const ProgressiveOverloadDetailScreen({super.key, this.initialFilter});

  @override
  ConsumerState<ProgressiveOverloadDetailScreen> createState() =>
      _ProgressiveOverloadDetailScreenState();
}

class _ProgressiveOverloadDetailScreenState
    extends ConsumerState<ProgressiveOverloadDetailScreen> {
  late OverloadBucket? _filter = widget.initialFilter;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(progressiveOverloadProvider);

    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader.pushed(
            title: 'Progressive overload',
            meta: 'Last 7 days',
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  child: Text('Error: $e', style: context.type.meta),
                ),
                data: (summary) => _buildContent(context, summary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ProgressiveOverloadSummary summary,
  ) {
    final items = _filter == null
        ? summary.items
        : summary.items.where((i) => i.bucket == _filter).toList();

    Widget choice(OverloadBucket? bucket, String label, int count) => Choice(
      label: '$label · $count',
      selected: _filter == bucket,
      onSelected: (_) => setState(() => _filter = bucket),
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        MediaQuery.of(context).padding.bottom + AppSpace.xl,
      ),
      children: [
        _SummaryCard(summary: summary),
        const SizedBox(height: AppSpace.cardGap),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            choice(null, 'All', summary.items.length),
            choice(OverloadBucket.weightUp, 'Weight up', summary.weightUpCount),
            choice(
              OverloadBucket.repsOrTimeUp,
              'Reps or time up',
              summary.repsOrTimeUpCount,
            ),
            choice(OverloadBucket.held, 'Held', summary.heldCount),
            choice(OverloadBucket.dropped, 'Dropped', summary.droppedCount),
            if (summary.firstTimeCount > 0)
              choice(
                OverloadBucket.firstTime,
                'Baseline',
                summary.firstTimeCount,
              ),
          ],
        ),
        const SizedBox(height: AppSpace.cardGap),
        if (items.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.filter_list_rounded,
              title: 'No exercises in this category this week.',
            ),
          )
        else
          AppCard.rows(
            children: [
              for (final item in items) ExerciseOverloadRow(item: item),
            ],
          ),
      ],
    );
  }
}

/// The headline: how many compared exercises progressed, with the change
/// since week 1 on the right.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final ProgressiveOverloadSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final vsW1 = summary.vsWeek1Pct;
    final firstTime = summary.firstTimeCount;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.sm,
        children: [
          CardHeader(
            label: 'Progressed',
            trailing: vsW1 != null
                ? Delta.of(vsW1, suffix: '% vs week 1')
                : null,
            value: vsW1 == null && firstTime > 0 ? 'Baseline week' : null,
          ),
          if (summary.totalCompared > 0)
            StatBlock(
              value: '${summary.overloadRatePct}%',
              caption:
                  '${summary.progressedCount} of ${summary.totalCompared} '
                  'compared exercises progressed',
            )
          else ...[
            Text(
              firstTime > 0
                  ? '$firstTime baseline exercise${firstTime == 1 ? '' : 's'} logged'
                  : 'No workouts logged this week',
              style: t.headline,
            ),
            Text(
              firstTime > 0
                  ? 'Week 1 sets your reference. Progressive overload is '
                        'measured from week 2.'
                  : 'Complete a session to track weight and rep overload.',
              style: t.meta,
            ),
          ],
        ],
      ),
    );
  }
}

/// One exercise: this rotation's best set against the previous one, the
/// change as a [Delta], and the change since week 1 under it.
class ExerciseOverloadRow extends StatelessWidget {
  const ExerciseOverloadRow({super.key, required this.item});

  final ExerciseOverloadItem item;

  /// Turns the provider's label ("↑ +7.5 kg", "= Held", "↓ -1 rep",
  /// "Week 1 Base") into a [Delta]: the arrow becomes the direction and
  /// colour, the sign is dropped.
  static Delta deltaFor(ExerciseOverloadItem item) {
    final raw = item.deltaLabel.trim();
    String rest(String s) =>
        s.substring(1).trim().replaceFirst(RegExp(r'^[+\-]'), '');
    if (raw.startsWith('↑')) return Delta.up(rest(raw));
    if (raw.startsWith('↓')) return Delta.down(rest(raw));
    if (raw.startsWith('=')) return Delta.neutral(rest(raw));
    if (item.bucket == OverloadBucket.firstTime) {
      return const Delta.neutral('Baseline');
    }
    return Delta.neutral(raw);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final vsW1 = item.vsWeek1Pct;
    final subtitle = item.bucket == OverloadBucket.firstTime
        ? '${item.currentSummary} · week 1 base'
        : item.previousSummary != null
        ? '${item.currentSummary} · was ${item.previousSummary}'
        : item.currentSummary;

    return ListRow(
      title: item.exercise.name,
      subtitle: subtitle,
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          deltaFor(item),
          if (vsW1 != null)
            Text(
              '${vsW1 >= 0 ? '+' : ''}${vsW1.toStringAsFixed(1)}% vs week 1',
              style: t.meta,
            ),
        ],
      ),
    );
  }
}
