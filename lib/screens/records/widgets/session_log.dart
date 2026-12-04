import 'package:flutter/material.dart';

import '../../../database/daos/sessions_dao.dart';
import '../../../database/daos/sets_dao.dart';
import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// The Log view's summary: total sessions, sessions in the last seven days
/// and total PRs, as three small stats in one card.
class SessionLogSummary extends StatelessWidget {
  const SessionLogSummary({
    super.key,
    required this.totalSessions,
    required this.lastSevenDays,
    required this.totalPrs,
  });

  final int totalSessions;
  final int lastSevenDays;
  final int totalPrs;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: StatBlock(
              label: 'Sessions',
              value: '$totalSessions',
              small: true,
            ),
          ),
          Expanded(
            child: StatBlock(
              label: 'Last 7 days',
              value: '$lastSevenDays',
              small: true,
            ),
          ),
          Expanded(
            child: StatBlock(label: 'PRs', value: '$totalPrs', small: true),
          ),
        ],
      ),
    );
  }
}

/// One logged session on the Log view: workout name, then date, program,
/// sets, volume and average RIR as one meta line, and a gold PR count when
/// the session set records. Tap opens the session.
class SessionLogRow extends StatelessWidget {
  const SessionLogRow({
    super.key,
    required this.entry,
    required this.stats,
    required this.onTap,
  });

  final SessionWithProgram entry;
  final SessionSetStats? stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = entry.session;
    final stats = this.stats;
    final meta = [
      fmtWeekdayDate(s.date),
      ?entry.programName,
      if (stats != null) ...[
        '${stats.setCount} sets',
        '${fmtThousands(stats.totalVolume)} kg',
        if (stats.avgRir != null) 'RIR ${fmtRir(stats.avgRir!)}',
      ],
    ].join(' · ');
    return ListRow(
      title: s.workoutName,
      subtitle: meta,
      onTap: onTap,
      chevron: true,
      trailing: stats != null && stats.prCount > 0
          ? StatusBadge.pr(label: '${stats.prCount}')
          : null,
    );
  }
}
