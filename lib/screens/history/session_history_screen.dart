import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/daos/sessions_dao.dart';
import '../../database/daos/sets_dao.dart';
import '../../providers/database_provider.dart';
import '../../providers/home_providers.dart';
import '../../providers/next_workout_provider.dart';
import '../../providers/session_providers.dart';
import '../../utils/rir_conversion.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../records/widgets/records_format.dart';
import 'session_detail_screen.dart';

/// Every logged session, newest first, in month groups (the same shape as
/// the Log view on the Progress tab). Tap a session to open it; swipe it
/// left to delete it.
class SessionHistoryScreen extends ConsumerWidget {
  const SessionHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionHistoryProvider);
    final statsAsync = ref.watch(allSessionStatsProvider);

    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader.pushed(title: 'History'),
          Expanded(
            child: sessionsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text('Error: $e', style: context.type.meta),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return const Center(
                    child: EmptyState(
                      icon: Icons.history_rounded,
                      title: 'No sessions logged yet',
                      message: 'Finished workouts show up here.',
                    ),
                  );
                }
                final stats = statsAsync.asData?.value ?? {};
                final months = _groupByMonth(entries);
                return MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      0,
                      AppSpace.gutter,
                      MediaQuery.of(context).padding.bottom + AppSpace.xl,
                    ),
                    children: [
                      for (final (i, m) in months.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.md),
                        GroupLabel(fmtMonth(m.month)),
                        AppCard.rows(
                          children: [
                            for (final entry in m.items)
                              _SessionRow(
                                entry: entry,
                                stats: stats[entry.session.id],
                                priorVolume: _priorVolume(
                                  entry,
                                  entries,
                                  stats,
                                ),
                                isMostRecent: entry == entries.first,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Volume of the previous session with the same workout name, for the
  /// row's change. Null when there is none or this session has no stats.
  static double? _priorVolume(
    SessionWithProgram entry,
    List<SessionWithProgram> entries,
    Map<int, SessionSetStats> stats,
  ) {
    if (stats[entry.session.id] == null) return null;
    final prior = entries.firstWhere(
      (e) =>
          e.session.workoutName == entry.session.workoutName &&
          e.session.date.isBefore(entry.session.date),
      orElse: () => entry,
    );
    if (prior == entry) return null;
    return stats[prior.session.id]?.totalVolume;
  }
}

/// Entries (already newest first) grouped by calendar month.
List<({DateTime month, List<SessionWithProgram> items})> _groupByMonth(
  List<SessionWithProgram> entries,
) {
  final months = <({DateTime month, List<SessionWithProgram> items})>[];
  for (final e in entries) {
    final d = e.session.date;
    if (months.isEmpty ||
        months.last.month.year != d.year ||
        months.last.month.month != d.month) {
      months.add((month: DateTime(d.year, d.month), items: []));
    }
    months.last.items.add(e);
  }
  return months;
}

/// One session: date tile, workout name, one meta line (program, week,
/// sets, volume, average RIR), the volume change against the previous
/// session of the same workout and a gold PR count.
class _SessionRow extends ConsumerWidget {
  final SessionWithProgram entry;
  final SessionSetStats? stats;
  final double? priorVolume;
  final bool isMostRecent;
  const _SessionRow({
    required this.entry,
    required this.stats,
    required this.priorVolume,
    required this.isMostRecent,
  });

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final session = entry.session;
    await db.setsDao.deleteSetsForSession(session.id);
    await db.sessionsDao.deleteSession(session.id);
    ref.invalidate(nextWodProvider);
    ref.invalidate(personalRecordsProvider);
    ref.invalidate(pointsScoreProvider);
    ref.invalidate(allSessionStatsProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${session.workoutName} deleted'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  String _meta() {
    final session = entry.session;
    final stats = this.stats;
    final week = session.weekNumber;
    return [
      if (entry.programName != null) ...[
        entry.programName!,
        if (week != null) 'week $week',
      ] else if (session.wodTemplateId != null && week == null)
        'Flash workout'
      else if (week != null)
        'Week $week',
      if (stats != null) ...[
        '${stats.setCount} sets',
        '${fmtThousands(stats.totalVolume)} kg',
        if (stats.avgRir != null) 'RIR ${fmtRir(stats.avgRir!)}',
      ],
    ].join(' · ');
  }

  Widget? _trailing() {
    final stats = this.stats;
    if (stats == null) return null;
    final prior = priorVolume;
    final delta = prior != null && prior != 0
        ? Delta.of(
            (stats.totalVolume - prior) / prior * 100,
            suffix: '%',
            decimals: 0,
          )
        : null;
    final pr = stats.prCount > 0
        ? StatusBadge.pr(label: '${stats.prCount}')
        : null;
    if (delta == null && pr == null) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: AppSpace.xs,
      children: [?pr, ?delta],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = entry.session;
    final meta = _meta();

    return Dismissible(
      key: ValueKey(session.id),
      direction: DismissDirection.endToStart,
      // Deleting removes the session and every set in it: ask first (#22).
      confirmDismiss: (_) async =>
          await showAppConfirm(
            context,
            title: 'Delete session?',
            message:
                'Remove ${session.workoutName} and all its sets from your '
                'history? This cannot be undone.',
            confirmLabel: 'Delete',
            destructive: true,
          ) ==
          true,
      onDismissed: (_) => _delete(context, ref),
      background: ColoredBox(
        color: c.wash(c.danger),
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: AppSpace.card),
            child: Icon(Icons.delete_outline_rounded, color: c.danger),
          ),
        ),
      ),
      child: ListRow(
        leading: DateTile(date: session.date, active: isMostRecent),
        title: session.workoutName,
        subtitle: meta.isEmpty ? null : meta,
        trailing: _trailing(),
        chevron: true,
        onTap: () => Navigator.of(context).push(
          glassRoute(SessionDetailScreen(session: session)),
        ),
      ),
    );
  }
}
