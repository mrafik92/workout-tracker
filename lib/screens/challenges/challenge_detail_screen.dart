import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/challenges_providers.dart';
import '../../providers/database_provider.dart';
import '../../widgets/ui/ui.dart';
import 'challenge_attempt_sheet.dart';
import 'widgets/challenge_cards.dart';

/// One personal challenge: the best attempt against the target, the
/// targets already conquered and every attempt. "Log attempt" is the
/// screen's one white button (or "Reopen and extend" once completed).
class ChallengeDetailScreen extends ConsumerWidget {
  final int challengeId;

  const ChallengeDetailScreen({super.key, required this.challengeId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final activeList =
        ref.watch(activeChallengesProvider).valueOrNull ?? const [];
    final completedList =
        ref.watch(completedChallengesProvider).valueOrNull ?? const [];

    final data = [
      ...activeList,
      ...completedList,
    ].where((c) => c.challenge.id == challengeId).firstOrNull;

    if (data == null) {
      return Scaffold(
        backgroundColor: c.background,
        body: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHeader.pushed(title: 'Challenge'),
            Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      );
    }

    final completed = data.challenge.isCompleted;
    final best = data.bestAttempt;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: data.exercise.name,
            meta: '${data.mode.shortLabel} challenge',
            trailing: IconAction.bare(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Delete challenge',
              onPressed: () => _confirmDelete(context, ref, data),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.xs,
                  AppSpace.gutter,
                  AppSpace.xl,
                ),
                children: [
                  ChallengeSummaryCard(
                    completed: completed,
                    bestLabel: best == null ? '—' : data.bestLabel,
                    targetLabel: data.targetLabel,
                    progress: data.progressFraction,
                    conqueredCount: data.conqueredCount,
                    onExtend: completed
                        ? null
                        : () => showExtendChallengeDialog(context, ref, data),
                  ),
                  if (data.milestones.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.cardGap),
                    ChallengeMilestonesCard(
                      milestones: [
                        for (final m in data.milestones)
                          (_fmtMilestone(data.mode, m), _fmtDate(m.achievedAt)),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpace.cardGap),
                  ChallengeAttemptsCard(
                    attempts: [
                      for (final a in data.attempts)
                        ChallengeAttemptRowData(
                          label: data.formatAttempt(a),
                          date: _fmtDate(a.date),
                          best: best?.id == a.id,
                          metTarget: data.isTargetMetBy(a),
                          onDelete: () async {
                            final confirmed = await showAppConfirm(
                              context,
                              title: 'Delete attempt?',
                              message:
                                  'Remove the ${data.formatAttempt(a)} attempt '
                                  'from ${_fmtDate(a.date)}?',
                              confirmLabel: 'Delete',
                              destructive: true,
                            );
                            if (confirmed != true) return;
                            await ref
                                .read(databaseProvider)
                                .challengesDao
                                .deleteAttempt(a.id);
                            ref.invalidate(activeChallengesProvider);
                            ref.invalidate(completedChallengesProvider);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ColoredBox(
            color: c.background,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.sm,
                  AppSpace.gutter,
                  AppSpace.lg,
                ),
                child: completed
                    ? PrimaryButton(
                        label: 'Reopen and extend',
                        icon: Icons.trending_up_rounded,
                        onPressed: () =>
                            showExtendChallengeDialog(context, ref, data),
                      )
                    : PrimaryButton(
                        label: 'Log attempt',
                        icon: data.exercise.isTimedMode
                            ? Icons.timer_outlined
                            : Icons.add_rounded,
                        onPressed: () =>
                            showChallengeAttemptSheet(context, ref, data),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ChallengeViewData data,
  ) async {
    final ok = await showAppConfirm(
      context,
      title: 'Delete challenge?',
      message:
          'Removes the "${data.exercise.name}" challenge and all its attempts.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok == true && context.mounted) {
      await ref
          .read(databaseProvider)
          .challengesDao
          .deleteChallenge(challengeId);
      ref.invalidate(activeChallengesProvider);
      ref.invalidate(completedChallengesProvider);
      if (context.mounted) Navigator.pop(context);
    }
  }

  String _fmtMilestone(ExerciseTrackingMode mode, ChallengeMilestone m) {
    switch (mode) {
      case ExerciseTrackingMode.timed:
        return fmtChallengeSec(m.targetDurationSeconds ?? 0);
      case ExerciseTrackingMode.bodyweightReps:
        return '${m.targetReps ?? 0} reps';
      case ExerciseTrackingMode.weightedReps:
        final w = fmtChallengeKg(m.targetWeightKg ?? 0);
        final r = m.targetReps ?? 1;
        return r == 1 ? '$w kg' : '$w kg × $r';
    }
  }

  String _fmtDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}
