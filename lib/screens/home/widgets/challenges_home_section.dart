import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/challenges_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../challenges/challenge_attempt_sheet.dart';
import '../../challenges/challenge_detail_screen.dart';
import '../../challenges/create_challenge_flow.dart';

/// Today's "Challenges" card: active personal challenges as rows (tap one
/// for its detail, "Attempt" to log a try), "New" in the header, and the
/// completed ones behind a link. Empty: an inline prompt to start one.
class ChallengesHomeSection extends ConsumerWidget {
  const ChallengesHomeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active =
        ref.watch(activeChallengesProvider).valueOrNull ??
        const <ChallengeViewData>[];
    final completed =
        ref.watch(completedChallengesProvider).valueOrNull ??
        const <ChallengeViewData>[];

    void create() => showCreateChallengeFlow(context, ref);

    if (active.isEmpty) {
      return AppCard(
        onTap: create,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.sm,
          children: [
            CardHeader(
              label: 'Challenges',
              trailing: completed.isEmpty
                  ? null
                  : TextAction(
                      label: '${completed.length} completed',
                      onPressed: () => _showCompletedSheet(context, completed),
                    ),
            ),
            EmptyState.inline(
              icon: Icons.flag_outlined,
              title: 'Start a personal challenge',
              message: 'Like 20 pull-ups or a 2:00 hang',
              action: TextAction(label: 'New', onPressed: create),
            ),
          ],
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            label: 'Challenges',
            trailing: TextAction(
              label: 'New',
              icon: Icons.add_rounded,
              onPressed: create,
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          for (final c in active) ChallengeRow(data: c),
          if (completed.isNotEmpty)
            TextAction(
              label: 'Show ${completed.length} completed',
              dense: true,
              onPressed: () => _showCompletedSheet(context, completed),
            ),
        ],
      ),
    );
  }

  void _showCompletedSheet(
    BuildContext context,
    List<ChallengeViewData> completed,
  ) {
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Completed challenges',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in completed)
              ListRow(
                icon: Icons.emoji_events_outlined,
                title: c.exercise.name,
                subtitle: 'Goal ${c.targetLabel} · best ${c.bestLabel}',
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    glassRoute(
                      ChallengeDetailScreen(
                        challengeId: c.challenge.id,
                        accentColor: context.colors.success,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// One active challenge: a small progress ring, name, progress line, and an
/// "Attempt" action. Tapping the row opens the challenge.
class ChallengeRow extends ConsumerWidget {
  const ChallengeRow({super.key, required this.data});

  final ChallengeViewData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final subtitle = [
      data.compactProgressLabel,
      '${data.progressPct}%',
      if (data.conqueredCount > 0) 'conquered ${data.conqueredCount}×',
    ].join(' · ');

    return ListRow(
      leading: SizedBox.square(
        dimension: 36,
        child: CircularProgressIndicator(
          value: data.progressFraction.clamp(0.0, 1.0),
          strokeWidth: 4,
          backgroundColor: c.surfaceHigh,
          valueColor: AlwaysStoppedAnimation<Color>(c.accent),
          strokeCap: StrokeCap.round,
        ),
      ),
      title: data.exercise.name,
      subtitle: subtitle,
      onTap: () => Navigator.of(context).push(
        glassRoute(
          ChallengeDetailScreen(
            challengeId: data.challenge.id,
            accentColor: c.accent,
          ),
        ),
      ),
      trailing: TextAction(
        label: 'Attempt',
        onPressed: () => showChallengeAttemptSheet(context, ref, data),
      ),
    );
  }
}
