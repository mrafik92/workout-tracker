import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/challenges_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../challenges/challenge_attempt_sheet.dart';
import '../../challenges/challenge_detail_screen.dart';
import '../../challenges/create_challenge_flow.dart';

/// Today's "Challenges" section: active personal challenges as rows in a
/// card (tap one for its detail, its round play button to log a try), and
/// beside the section label the completed ones and "New". Empty: an inline
/// prompt to start one.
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
      return CardSection(
        label: 'Challenges',
        trailing: completed.isEmpty
            ? null
            : TextAction(
                label: '${completed.length} completed',
                onPressed: () => _showCompletedSheet(context, completed),
              ),
        children: [
          AppCard(
            onTap: create,
            child: EmptyState.inline(
              icon: Icons.flag_outlined,
              title: 'Start a personal challenge',
              message: 'Like 20 pull-ups or a 2:00 hang',
              action: TextAction(label: 'New', onPressed: create),
            ),
          ),
        ],
      );
    }

    return CardSection(
      label: 'Challenges',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (completed.isNotEmpty) ...[
            TextAction(
              label: '${completed.length} done',
              onPressed: () => _showCompletedSheet(context, completed),
            ),
            const SizedBox(width: AppSpace.md),
          ],
          TextAction(label: 'New', icon: Icons.add_rounded, onPressed: create),
        ],
      ),
      children: [
        AppCard.rows(children: [for (final c in active) ChallengeRow(data: c)]),
      ],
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
                      ChallengeDetailScreen(challengeId: c.challenge.id),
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

/// One active challenge: a small progress ring, name, progress line, and a
/// round play button ([RoundAction]) to attempt it. Tapping the row opens
/// the challenge.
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
      onTap: () => Navigator.of(
        context,
      ).push(glassRoute(ChallengeDetailScreen(challengeId: data.challenge.id))),
      trailing: RoundAction(
        icon: Icons.play_arrow_rounded,
        label: 'Attempt ${data.exercise.name}',
        onPressed: () => showChallengeAttemptSheet(context, ref, data),
      ),
    );
  }
}
