import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';

/// The Fasting screen's history (spec §6.2): one [ListRow] per timed fast
/// and per logged fast day, newest first, in one [AppCard.rows]. A fast
/// shows "16 h 05 m of 16 h" and a `success` check when it reached its
/// target. Tapping a row opens its edit sheet.
///
/// Shows the newest [initialCount] rows, then "Show all N".
class FastingHistoryList extends StatefulWidget {
  const FastingHistoryList({
    super.key,
    required this.fasts,
    required this.fastDays,
    required this.now,
    required this.onFastTap,
    required this.onFastDayTap,
    this.initialCount = 10,
  });

  final List<FastSpan> fasts;
  final List<FastDayLog> fastDays;
  final DateTime now;
  final ValueChanged<FastSpan> onFastTap;
  final ValueChanged<FastDayLog> onFastDayTap;
  final int initialCount;

  @override
  State<FastingHistoryList> createState() => _FastingHistoryListState();
}

class _FastingHistoryListState extends State<FastingHistoryList> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = widget.now;
    final rows = <(DateTime, Widget)>[
      for (final f in widget.fasts)
        (
          f.startedAt,
          ListRow(
            key: ValueKey('fast-${f.id}'),
            title: rowDate(f.startedAt, now),
            subtitle: f.isOpen
                ? 'Running · ${fastLength(f.durationAt(now))} of '
                      '${fastTarget(f.targetMinutes)}'
                : '${fastLength(f.durationAt(now))} of '
                      '${fastTarget(f.targetMinutes)}',
            trailing: f.reachedTargetAt(now)
                ? Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: c.success,
                    semanticLabel: 'Goal reached',
                  )
                : null,
            chevron: false,
            onTap: () => widget.onFastTap(f),
          ),
        ),
      for (final d in widget.fastDays)
        (
          d.day,
          ListRow(
            key: ValueKey('fast-day-${d.id}'),
            title: rowDate(d.day, now),
            subtitle:
                'Fast day · ${fastDayKcalLabel(d.type, d.kcalTarget)} · '
                '${fastDayStatusLabel(d.status).toLowerCase()}',
            trailing: d.status == FastDayStatus.done
                ? Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: c.success,
                    semanticLabel: 'Done',
                  )
                : null,
            chevron: false,
            onTap: () => widget.onFastDayTap(d),
          ),
        ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    if (rows.isEmpty) {
      return const AppCard(
        child: EmptyState.inline(
          icon: Icons.history_rounded,
          title: 'No fasts yet',
          message: 'Finished fasts and logged fast days show here.',
        ),
      );
    }

    final shown = _all ? rows : rows.take(widget.initialCount).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard.rows(children: [for (final r in shown) r.$2]),
        if (rows.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextAction(
              label: 'Show all ${rows.length}',
              onPressed: () => setState(() => _all = true),
            ),
          ),
      ],
    );
  }
}
