import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/program_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../week_wods_screen.dart';

/// The active program with its week progress. Opens the week view.
class ActiveProgramCard extends ConsumerWidget {
  const ActiveProgramCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programAsync = ref.watch(activeProgramProvider);
    final phasesAsync = ref.watch(activePhasesProvider);
    final weekAsync = ref.watch(currentProgramWeekProvider);

    return programAsync.when(
      loading: () => const _CardSkeleton(),
      error: (e, _) => const SizedBox.shrink(),
      data: (program) {
        if (program == null) return const SizedBox.shrink();

        final phases = phasesAsync.valueOrNull ?? [];
        // Use only the first phase duration — programs are single-phase in the
        // current UI; extra legacy phases from the old multi-phase editor must
        // not inflate this number.
        final totalWeeks = phases.isNotEmpty ? phases.first.durationWeeks : 0;
        final currentWeek = weekAsync.valueOrNull ?? 1;
        final progress = totalWeeks > 0 ? (currentWeek - 1) / totalWeeks : 0.0;

        final activePhases = phases.where((p) => p.durationWeeks > 0).toList();
        String? phaseName;
        if (activePhases.length > 1) {
          int acc = 0;
          for (final ph in activePhases) {
            if (currentWeek <= acc + ph.durationWeeks) {
              phaseName = ph.name;
              break;
            }
            acc += ph.durationWeeks;
          }
        }

        final t = context.type;
        final remaining = (totalWeeks - currentWeek + 1).clamp(0, totalWeeks);
        return AppCard(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).push(glassRoute(const WeekWodsScreen()));
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              CardHeader(label: 'Active program', value: phaseName),
              Text(
                program.name,
                style: t.headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              ProgressBar(value: progress),
              Text(
                'Week $currentWeek of $totalWeeks · '
                '$remaining week${remaining == 1 ? '' : 's'} left',
                style: t.meta,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(child: SizedBox(height: 96));
  }
}
