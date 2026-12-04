import 'package:flutter/material.dart';

import '../../../models/personal_record_entry.dart';
import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// One lift on the BW ratio view: its estimated 1RM as a multiple of
/// bodyweight, its strength tier, and progress to the next tier. Lives in a
/// `ReorderableListView` at [index]: the handle on the left drags it, a
/// swipe to the left or the cross removes it, a tap opens its history.
class MilestoneCard extends StatelessWidget {
  const MilestoneCard({
    super.key,
    required this.index,
    required this.pr,
    required this.bodyweightKg,
    required this.onRemove,
    required this.onTap,
  });

  final int index;
  final PersonalRecordEntry pr;
  final double bodyweightKg;
  final VoidCallback onRemove;
  final VoidCallback onTap;

  static List<double> _tiersForLift(String name) {
    final n = name.toLowerCase();
    if (n.contains('deadlift') || n.contains('rdl') || n.contains('romanian')) {
      return const [1.0, 1.25, 1.5, 2.0, 2.5];
    }
    if (n.contains('squat') || n.contains('leg press')) {
      return const [0.75, 1.0, 1.25, 1.75, 2.25];
    }
    if (n.contains('overhead') || n.contains('shoulder press')) {
      return const [0.4, 0.55, 0.75, 0.95, 1.15];
    }
    return const [0.5, 0.75, 1.0, 1.25, 1.5];
  }

  static const _tierNames = [
    'Starter',
    'Novice',
    'Intermediate',
    'Advanced',
    'Elite',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;

    final tiers = _tiersForLift(pr.exerciseName);
    final ratio = bodyweightKg > 0 ? pr.estimatedOneRm / bodyweightKg : 0.0;
    var achievedIdx = -1;
    for (var i = 0; i < tiers.length; i++) {
      if (ratio >= tiers[i]) achievedIdx = i;
    }
    final tierLabel = achievedIdx >= 0
        ? _tierNames[achievedIdx]
        : 'Building base';
    final hasNextTier = achievedIdx + 1 < tiers.length;
    final nextTierMultiplier = hasNextTier
        ? tiers[achievedIdx + 1]
        : tiers.last * 1.15;
    final nextTargetKg =
        ((nextTierMultiplier * bodyweightKg) * 2).round() / 2.0;
    final prevTargetKg = achievedIdx >= 0
        ? tiers[achievedIdx] * bodyweightKg
        : 0.0;
    final span = (nextTargetKg - prevTargetKg).clamp(1.0, 999.0);
    final tierProgress = ((pr.estimatedOneRm - prevTargetKg) / span).clamp(
      0.05,
      1.0,
    );
    final awayKg = (nextTargetKg - pr.estimatedOneRm).clamp(0.0, 999.0);
    final nextName = hasNextTier
        ? _tierNames[achievedIdx + 1]
        : '${nextTierMultiplier.toStringAsFixed(2)}×';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: Dismissible(
        key: ValueKey('dismiss_milestone_${pr.exerciseId}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onRemove(),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: AppSpace.xl),
          decoration: BoxDecoration(
            color: c.wash(c.danger),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Icon(Icons.delete_outline_rounded, color: c.danger),
        ),
        child: AppCard(
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.xs,
            AppSpace.xs,
            AppSpace.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Semantics(
                      label: 'Reorder',
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 20,
                          color: c.textFaint,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      pr.exerciseName,
                      style: t.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconAction.bare(
                    icon: Icons.close_rounded,
                    tooltip: 'Remove from BW ratio',
                    onPressed: onRemove,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.sm,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: StatBlock(
                            value: ratio.toStringAsFixed(2),
                            unit: '× bodyweight',
                            small: true,
                          ),
                        ),
                        Text(tierLabel, style: t.meta.copyWith(color: c.text)),
                      ],
                    ),
                    ProgressBar(value: tierProgress),
                    Text(
                      'Est. 1RM ~${fmtKg(pr.estimatedOneRm)} kg · '
                      '${fmtKg(awayKg)} kg to $nextName '
                      '(${fmtKg(nextTargetKg)} kg)',
                      style: t.meta,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
