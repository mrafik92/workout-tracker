import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/weekly_muscle_volume.dart';
import '../../../providers/muscle_volume_provider.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../reports/weekly_muscle_report_screen.dart';

/// "Muscle volume" entry point (design.md §4.1): how many muscles are in
/// their optimal range over the last 7 days. Opens
/// [WeeklyMuscleReportScreen].
class MuscleVolumeHomeCard extends ConsumerWidget {
  const MuscleVolumeHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(weeklyMuscleVolumeProvider);
    final unmapped = ref.watch(unmappedExerciseCountProvider).valueOrNull ?? 0;
    final t = context.type;

    return AppCard(
      onTap: () => Navigator.of(
        context,
      ).push(glassRoute(const WeeklyMuscleReportScreen())),
      child: reportAsync.when(
        loading: () => const SizedBox(height: 72),
        error: (_, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.sm,
          children: [
            const CardHeader(label: 'Muscle volume'),
            Text('Could not load muscle volume', style: t.meta),
          ],
        ),
        data: (report) =>
            MuscleVolumeSummary(report: report, unmappedCount: unmapped),
      ),
    );
  }
}

/// The card's content, data in.
class MuscleVolumeSummary extends StatelessWidget {
  const MuscleVolumeSummary({
    super.key,
    required this.report,
    required this.unmappedCount,
  });

  final List<WeeklyMuscleVolume> report;
  final int unmappedCount;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final under = report
        .where((m) => m.status == MuscleVolumeStatus.undertrained)
        .length;
    final over = report
        .where((m) => m.status == MuscleVolumeStatus.overtrained)
        .length;
    final optimal = report.length - under - over;
    final hasAnyVolume = report.any((m) => m.effectiveSets > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.sm,
      children: [
        CardHeader(
          label: 'Muscle volume',
          value: unmappedCount > 0 ? '$unmappedCount unmapped' : 'Last 7 days',
        ),
        if (!hasAnyVolume) ...[
          Text('No volume this week', style: t.headline),
          Text('Open the report to plan your next week', style: t.meta),
        ] else ...[
          StatBlock(
            value: '$optimal / ${report.length}',
            unit: 'optimal',
            caption: '$under under · $over over',
          ),
          ProgressBar(value: report.isEmpty ? 0 : optimal / report.length),
        ],
      ],
    );
  }
}
