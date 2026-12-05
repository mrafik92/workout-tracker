import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/daos/sessions_dao.dart';
import '../../database/daos/sets_dao.dart';
import '../../providers/challenges_providers.dart';
import '../../providers/database_provider.dart';
import '../../providers/fasted_training_providers.dart';
import '../../providers/session_providers.dart';
import '../../services/feature_flags.dart';
import '../../utils/rir_conversion.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../challenges/challenge_detail_screen.dart';
import '../records/widgets/records_format.dart';
import 'session_detail_screen.dart';

/// Every logged session and challenge attempt, newest first, in month
/// groups. Tap a session to open it, or an attempt to open its challenge;
/// swipe either left to delete it.
class SessionHistoryScreen extends ConsumerWidget {
  const SessionHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionHistoryProvider);
    final attemptsAsync = ref.watch(challengeAttemptHistoryProvider);
    final statsAsync = ref.watch(allSessionStatsProvider);

    Widget body;
    final error = sessionsAsync.error ?? attemptsAsync.error;
    if (error != null) {
      body = Center(child: Text('Error: $error', style: context.type.meta));
    } else if (!sessionsAsync.hasValue || !attemptsAsync.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final sessions = sessionsAsync.requireValue;
      final items = _mergeNewestFirst(sessions, attemptsAsync.requireValue);
      if (items.isEmpty) {
        body = const Center(
          child: EmptyState(
            icon: Icons.history_rounded,
            title: 'Nothing logged yet',
            message: 'Finished workouts and challenge attempts show up here.',
          ),
        );
      } else {
        final stats = statsAsync.asData?.value ?? {};
        final months = _groupByMonth(items);
        body = MediaQuery.removePadding(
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
                    for (final item in m.items)
                      switch (item) {
                        _SessionItem(:final entry) => _SessionRow(
                          entry: entry,
                          stats: stats[entry.session.id],
                          priorVolume: _priorVolume(entry, sessions, stats),
                          isMostRecent: item == items.first,
                        ),
                        _AttemptItem(:final entry) => _AttemptRow(
                          entry: entry,
                          isMostRecent: item == items.first,
                        ),
                      },
                  ],
                ),
              ],
            ],
          ),
        );
      }
    }

    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader.pushed(title: 'History'),
          Expanded(child: body),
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

/// One row of the History list: a session or a challenge attempt.
sealed class _HistoryItem {
  const _HistoryItem();
  DateTime get date;
}

class _SessionItem extends _HistoryItem {
  const _SessionItem(this.entry);
  final SessionWithProgram entry;
  @override
  DateTime get date => entry.session.date;
}

class _AttemptItem extends _HistoryItem {
  const _AttemptItem(this.entry);
  final ChallengeAttemptHistoryEntry entry;
  @override
  DateTime get date => entry.attempt.date;
}

/// Sessions and attempts (each already newest first) merged newest first.
/// On the same instant a session comes before an attempt.
List<_HistoryItem> _mergeNewestFirst(
  List<SessionWithProgram> sessions,
  List<ChallengeAttemptHistoryEntry> attempts,
) {
  final out = <_HistoryItem>[];
  var i = 0, j = 0;
  while (i < sessions.length || j < attempts.length) {
    final takeSession =
        j >= attempts.length ||
        (i < sessions.length &&
            !sessions[i].session.date.isBefore(attempts[j].attempt.date));
    out.add(
      takeSession ? _SessionItem(sessions[i++]) : _AttemptItem(attempts[j++]),
    );
  }
  return out;
}

/// Items (already newest first) grouped by calendar month.
List<({DateTime month, List<_HistoryItem> items})> _groupByMonth(
  List<_HistoryItem> items,
) {
  final months = <({DateTime month, List<_HistoryItem> items})>[];
  for (final e in items) {
    final d = e.date;
    if (months.isEmpty ||
        months.last.month.year != d.year ||
        months.last.month.month != d.month) {
      months.add((month: DateTime(d.year, d.month), items: []));
    }
    months.last.items.add(e);
  }
  return months;
}

/// The red swipe-to-delete background shared by both row kinds.
class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.wash(c.danger),
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: AppSpace.card),
          child: Icon(Icons.delete_outline_rounded, color: c.danger),
        ),
      ),
    );
  }
}

/// One challenge attempt: date tile, exercise name, "Challenge" with the
/// result and the target (or "target met"), and a gold "Best" badge on the
/// challenge's best attempt. Tap opens the challenge.
class _AttemptRow extends ConsumerWidget {
  final ChallengeAttemptHistoryEntry entry;
  final bool isMostRecent;
  const _AttemptRow({required this.entry, required this.isMostRecent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempt = entry.attempt;
    final data = entry.challenge;
    final result = data.formatAttempt(attempt);
    final meta = [
      'Challenge',
      result,
      entry.metTarget ? 'target met' : 'target ${data.targetLabel}',
    ].join(' · ');

    return Dismissible(
      key: ValueKey('attempt-${attempt.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async =>
          await showAppConfirm(
            context,
            title: 'Delete attempt?',
            message:
                'Remove the $result ${data.exercise.name} attempt from '
                'your challenge history? This cannot be undone.',
            confirmLabel: 'Delete',
            destructive: true,
          ) ==
          true,
      onDismissed: (_) =>
          ref.read(databaseProvider).challengesDao.deleteAttempt(attempt.id),
      background: const _DeleteBackground(),
      child: ListRow(
        leading: DateTile(date: attempt.date, active: isMostRecent),
        title: data.exercise.name,
        subtitle: meta,
        trailing: entry.isBest ? const StatusBadge.pr(label: 'Best') : null,
        chevron: true,
        onTap: () => Navigator.of(context).push(
          glassRoute(ChallengeDetailScreen(challengeId: data.challenge.id)),
        ),
      ),
    );
  }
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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${session.workoutName} deleted'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// [showFasted]: the fasting flag is on, so a fasted session adds
  /// "Fasted 16 h" (fasting spec §5.4).
  String _meta({required bool showFasted}) {
    final session = entry.session;
    final fasted = showFasted ? session.fastedMinutes : null;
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
      if (fasted != null) fastedLabel(fasted),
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
    final session = entry.session;
    final meta = _meta(
      showFasted: ref.watch(featureEnabledProvider(AppFeature.fasting)),
    );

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
      background: const _DeleteBackground(),
      child: ListRow(
        leading: DateTile(date: session.date, active: isMostRecent),
        title: session.workoutName,
        subtitle: meta.isEmpty ? null : meta,
        trailing: _trailing(),
        chevron: true,
        onTap: () => Navigator.of(
          context,
        ).push(glassRoute(SessionDetailScreen(session: session))),
      ),
    );
  }
}
