import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/home_providers.dart';
import '../../../widgets/ui/ui.dart';

/// The top weight of the chart exercise over its sessions, as a line.
class StrengthChartCard extends ConsumerWidget {
  const StrengthChartCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exerciseAsync = ref.watch(chartExerciseProvider);

    return exerciseAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (exercise) {
        if (exercise == null) return const SizedBox.shrink();
        return _ChartContent(
          exerciseId: exercise.id,
          exerciseName: exercise.name,
        );
      },
    );
  }
}

class _ChartContent extends ConsumerWidget {
  final int exerciseId;
  final String exerciseName;
  const _ChartContent({required this.exerciseId, required this.exerciseName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(strengthHistoryProvider(exerciseId));
    final t = context.type;

    return AppCard(
      child: historyAsync.when(
        loading: () => const SizedBox(height: 120),
        error: (e, _) => Text('Error: $e', style: t.meta),
        data: (history) {
          if (history.length < 2) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.sm,
              children: [
                CardHeader(label: exerciseName),
                Text(
                  'Log at least 2 sessions to see your progress chart.',
                  style: t.meta,
                ),
              ],
            );
          }
          final weights = [for (final h in history) h.maxWeightKg];
          final gained = weights.last - weights.first;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              CardHeader(
                label: exerciseName,
                trailing: Delta.of(gained, suffix: ' kg'),
              ),
              StatBlock(
                value: _kg(weights.last),
                unit: 'kg',
                caption: 'Top set · ${history.length} sessions',
              ),
              Sparkline(values: weights),
            ],
          );
        },
      ),
    );
  }
}

String _kg(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
