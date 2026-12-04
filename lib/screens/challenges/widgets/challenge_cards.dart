import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// The top card of a challenge: the best attempt as the big number (the
/// label says when the challenge is completed), progress towards the
/// goal as a bar, the goal and percentage under it, and "Extend target" for
/// an open challenge. A green badge counts the targets already conquered.
/// Every challenge gets the same neutral card.
class ChallengeSummaryCard extends StatelessWidget {
  const ChallengeSummaryCard({
    super.key,
    required this.completed,
    required this.bestLabel,
    required this.targetLabel,
    required this.progress,
    required this.conqueredCount,
    this.onExtend,
  });

  final bool completed;

  /// The best attempt ("60 kg × 5", "1:30", "20 reps"); "—" when none.
  final String bestLabel;
  final String targetLabel;

  /// 0–1 towards the target.
  final double progress;
  final int conqueredCount;

  /// "Extend target"; null hides it (a completed challenge reopens from the
  /// screen's primary button instead).
  final VoidCallback? onExtend;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          CardHeader(
            label: completed ? 'Completed · best attempt' : 'Best attempt',
            trailing: conqueredCount > 0
                ? StatusBadge(
                    label: conqueredCount == 1
                        ? '1 target conquered'
                        : '$conqueredCount targets conquered',
                    tone: BadgeTone.success,
                  )
                : null,
          ),
          StatBlock(value: bestLabel),
          const SizedBox(height: AppSpace.xs),
          completed
              ? ProgressBar.complete(value: progress)
              : ProgressBar(value: progress),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Goal $targetLabel · $pct%',
                  style: t.meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onExtend != null)
                TextAction(
                  label: 'Extend target',
                  dense: true,
                  onPressed: onExtend,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One attempt for [ChallengeAttemptsCard].
class ChallengeAttemptRowData {
  const ChallengeAttemptRowData({
    required this.label,
    required this.date,
    required this.best,
    required this.metTarget,
    required this.onDelete,
  });

  /// "60 kg × 5", "1:30", "20 reps".
  final String label;

  /// Already formatted ("4 Dec 2026").
  final String date;
  final bool best;
  final bool metTarget;
  final VoidCallback onDelete;
}

/// Every attempt, newest first, as plain rows: the result, the date (and
/// "target met"), the gold "Best" badge on the best one, and a quiet delete.
class ChallengeAttemptsCard extends StatelessWidget {
  const ChallengeAttemptsCard({super.key, required this.attempts});

  final List<ChallengeAttemptRowData> attempts;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(label: 'Attempts', value: '${attempts.length}'),
          if (attempts.isEmpty)
            const EmptyState(
              icon: Icons.flag_outlined,
              title: 'No attempts yet',
              message: 'Log one to start tracking your best',
            )
          else ...[
            const SizedBox(height: AppSpace.xs),
            for (final a in attempts)
              ListRow(
                title: a.label,
                subtitle: a.metTarget ? '${a.date} · target met' : a.date,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (a.best) const StatusBadge.pr(label: 'Best'),
                    IconAction.bare(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Delete attempt',
                      onPressed: a.onDelete,
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The targets already conquered, newest first, one row each
/// with the day it fell.
class ChallengeMilestonesCard extends StatelessWidget {
  const ChallengeMilestonesCard({super.key, required this.milestones});

  /// (target, date) pairs, already formatted.
  final List<(String, String)> milestones;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(label: 'Targets conquered', value: '${milestones.length}'),
          const SizedBox(height: AppSpace.xs),
          for (final (target, date) in milestones)
            ListRow(icon: Icons.check_rounded, title: target, value: date),
        ],
      ),
    );
  }
}
