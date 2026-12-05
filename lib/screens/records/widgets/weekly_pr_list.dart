// lib/screens/records/widgets/weekly_pr_list.dart

import 'package:flutter/material.dart';
import '../../../models/weekly_pr_entry.dart';
import '../../../widgets/ui/ui.dart';

/// This week's personal records: optionally a [TileHeader] (gold star,
/// "Personal records"), then plain name / set rows in gold. Shows
/// [collapsedCount] rows, then "Show all N" expands the list in place.
/// Lives at the top of Progress → Goals; Today links to it.
class WeeklyPRList extends StatefulWidget {
  const WeeklyPRList({
    super.key,
    required this.prs,
    this.collapsedCount = 3,
    this.showHeader = true,
  });

  final List<WeeklyPREntry> prs;
  final int collapsedCount;

  /// False under a [GroupLabel] that already names the list.
  final bool showHeader;

  @override
  State<WeeklyPRList> createState() => _WeeklyPRListState();
}

class _WeeklyPRListState extends State<WeeklyPRList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final prs = widget.prs;
    final canCollapse = prs.length > widget.collapsedCount;
    final shown = _expanded || !canCollapse
        ? prs
        : prs.take(widget.collapsedCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeader) ...[
          TileHeader(
            icon: Icons.star_rounded,
            color: context.colors.gold,
            title: 'Personal records',
          ),
          // The same step from header to content as the cards beside it.
          const SizedBox(height: AppSpace.md),
        ],
        for (final (i, pr) in shown.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  pr.exerciseName,
                  style: t.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Text(
                '${_kg(pr.weightKg)} kg × ${pr.reps}',
                style: t.meta.copyWith(
                  color: context.colors.gold,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
        if (canCollapse) ...[
          const SizedBox(height: AppSpace.xs),
          TextAction(
            label: _expanded ? 'Show less' : 'Show all ${prs.length}',
            dense: true,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ],
      ],
    );
  }
}

String _kg(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
