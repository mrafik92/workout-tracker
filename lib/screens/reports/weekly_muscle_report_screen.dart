import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/weekly_muscle_volume.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/anatomical_body_map.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../../widgets/volume_status_pill.dart';
import '../settings/exercise_library_screen.dart';

/// FR-007/FR-012/FR-014, design.md §4: the athlete-facing Muscle Volume
/// report. Supports both Program Volume Analysis ([phaseId] != null, planned
/// sets across 1 full rotation of the program's WODs) and rolling 7-day
/// volume ([phaseId] == null).
class WeeklyMuscleReportScreen extends ConsumerWidget {
  final int? phaseId;
  final String? programName;
  const WeeklyMuscleReportScreen({super.key, this.phaseId, this.programName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = phaseId != null
        ? ref.watch(phaseMuscleVolumeProvider(phaseId!))
        : ref.watch(weeklyMuscleVolumeProvider);
    final unmappedAsync = ref.watch(unmappedExerciseCountProvider);
    final isProgram = phaseId != null;
    final meta = isProgram
        ? '${programName ?? 'Program'} · one rotation'
        : 'Last 7 days';

    return Scaffold(
      body: Column(
        children: [
          ScreenHeader.pushed(
            title: 'Muscle volume',
            meta: meta,
            trailing: IconAction.bare(
              icon: Icons.info_outline_rounded,
              tooltip: 'What does this mean?',
              onPressed: () => _showInfoSheet(
                context,
                body:
                    'This report estimates useful weekly work for each muscle. '
                    'Primary muscles count as 1 set. Secondary muscles count as '
                    '0.5. Very easy sets count less. Each muscle is then marked '
                    'Undertrained, Optimal, or Overtrained based on the app\'s '
                    'built-in weekly ranges.',
                note:
                    'These are coaching signals, not medical diagnoses. If this '
                    'is an intentional deload, seeing more Undertrained muscles '
                    'can be expected.',
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: reportAsync.when(
                loading: () => const _LoadingBody(),
                error: (e, _) => _ErrorBody(
                  onRetry: () {
                    if (phaseId != null) {
                      ref.invalidate(phaseMuscleVolumeProvider(phaseId!));
                    } else {
                      ref.invalidate(weeklyMuscleVolumeProvider);
                    }
                  },
                ),
                data: (report) => _ReportBody(
                  report: report,
                  unmappedCount: unmappedAsync.valueOrNull ?? 0,
                  isProgram: isProgram,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The "What does this mean?" sheet. The header and the link at the end of
/// the report open it with slightly different copy.
void _showInfoSheet(
  BuildContext context, {
  required String body,
  String? note,
}) {
  showAppSheet<void>(
    context,
    builder: (ctx) => AppSheet(
      title: 'What does this mean?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.md,
        children: [
          Text(body, style: ctx.type.body),
          if (note != null) Text(note, style: ctx.type.meta),
        ],
      ),
    ),
  );
}

String _fmtSets(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

EdgeInsets _listPadding(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpace.gutter,
  0,
  AppSpace.gutter,
  MediaQuery.of(context).padding.bottom + AppSpace.xl,
);

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _listPadding(context),
      children: [
        const AppCard(child: SizedBox(height: 360)),
        for (var i = 0; i < 3; i++) ...[
          const SizedBox(height: AppSpace.cardGap),
          const AppCard(child: SizedBox(height: 72)),
        ],
      ],
    );
  }
}

class _ErrorBody extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorBody({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _listPadding(context),
      children: [
        AppCard(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load muscle volume',
            message: 'Try again. Your workout history is unchanged.',
            action: SecondaryButton(
              label: 'Retry',
              expand: false,
              onPressed: onRetry,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportBody extends StatelessWidget {
  final List<WeeklyMuscleVolume> report;
  final int unmappedCount;
  final bool isProgram;
  const _ReportBody({
    required this.report,
    required this.unmappedCount,
    required this.isProgram,
  });

  @override
  Widget build(BuildContext context) {
    final under = report
        .where((m) => m.status == MuscleVolumeStatus.undertrained)
        .toList();
    final over = report
        .where((m) => m.status == MuscleVolumeStatus.overtrained)
        .toList();
    final hasAnyVolume = report.any((m) => m.effectiveSets > 0);
    final period = isProgram ? 'per rotation' : 'this week';

    // Needs-attention: overtrained first (most-above-range first), then
    // undertrained (farthest-below-range first) — design.md §4.5.
    final attention = [
      ...over..sort(
        (a, b) => (b.effectiveSets - b.landmark.mrv).compareTo(
          a.effectiveSets - a.landmark.mrv,
        ),
      ),
      ...under..sort(
        (a, b) => (a.effectiveSets - a.landmark.mev).compareTo(
          b.effectiveSets - b.landmark.mev,
        ),
      ),
    ].take(5).toList();

    final byRegion = <String, List<WeeklyMuscleVolume>>{};
    for (final region in kMusclesByRegion.keys) {
      byRegion[region] = report.where((m) => m.region == region).toList();
    }

    return ListView(
      padding: _listPadding(context),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardHeader(label: 'Volume map'),
              const SizedBox(height: AppSpace.xs),
              AnatomicalBodyMap(report: report, period: period),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.cardGap),
        _SummaryCard(
          under: under.length,
          optimal: report.length - under.length - over.length,
          over: over.length,
          hasAnyVolume: hasAnyVolume,
          isProgram: isProgram,
        ),
        if (unmappedCount > 0) ...[
          const SizedBox(height: AppSpace.cardGap),
          _UnmappedCard(count: unmappedCount),
        ],
        if (attention.isNotEmpty) ...[
          const SizedBox(height: AppSpace.cardGap),
          _NeedsAttentionCard(items: attention),
        ],
        for (final entry in byRegion.entries)
          if (entry.value.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            _RegionLabel(region: entry.key, muscles: entry.value),
            AppCard.rows(
              children: [
                for (final m in entry.value)
                  _MuscleRow(volume: m, period: period),
              ],
            ),
          ],
        const SizedBox(height: AppSpace.md),
        Center(
          child: TextAction(
            label: 'What does this mean?',
            icon: Icons.info_outline_rounded,
            onPressed: () => _showInfoSheet(
              context,
              body:
                  'This report estimates useful weekly work for each muscle. '
                  'Primary muscles count as 1 set. Secondary muscles count as '
                  '0.5. Very easy sets count less. Circuit rounds count each '
                  'completed exercise inside the circuit.',
            ),
          ),
        ),
      ],
    );
  }
}

/// Counts of muscles under, in and over range, as three stats in one card.
class _SummaryCard extends StatelessWidget {
  final int under;
  final int optimal;
  final int over;
  final bool hasAnyVolume;
  final bool isProgram;
  const _SummaryCard({
    required this.under,
    required this.optimal,
    required this.over,
    required this.hasAnyVolume,
    required this.isProgram,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final String supporting;
    if (!hasAnyVolume) {
      supporting = isProgram
          ? 'No sets planned yet. Every muscle starts at zero.'
          : 'No workouts in the last 7 days. Every muscle starts at zero. '
                'Use this as a deload check or plan your next session.';
    } else if (under == 0 && over == 0) {
      supporting = 'All optimal. Your muscle volume is balanced.';
    } else {
      supporting =
          'Start with the muscles flagged below before changing the whole plan.';
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Muscles by status'),
          Row(
            children: [
              Expanded(
                child: StatBlock(label: 'Undertrained', value: '$under'),
              ),
              Expanded(
                child: StatBlock(label: 'Optimal', value: '$optimal'),
              ),
              Expanded(
                child: StatBlock(label: 'Overtrained', value: '$over'),
              ),
            ],
          ),
          Text(supporting, style: t.meta),
        ],
      ),
    );
  }
}

class _UnmappedCard extends StatelessWidget {
  final int count;
  const _UnmappedCard({required this.count});

  @override
  Widget build(BuildContext context) {
    final plural = count == 1 ? '' : 's';
    void open() =>
        Navigator.of(context).push(glassRoute(const ExerciseLibraryScreen()));
    return AppCard(
      onTap: open,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(icon: Icons.assignment_late_outlined),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count exercise$plural need muscle assignment',
                  style: context.type.body,
                ),
                Text(
                  'They are not counted in muscle volume until reviewed.',
                  style: context.type.meta,
                ),
                const SizedBox(height: AppSpace.xs),
                TextAction(
                  label: 'Review assignments',
                  dense: true,
                  onPressed: open,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NeedsAttentionCard extends StatelessWidget {
  final List<WeeklyMuscleVolume> items;
  const _NeedsAttentionCard({required this.items});

  static String _nextStep(MuscleVolumeStatus status) => switch (status) {
    MuscleVolumeStatus.undertrained =>
      'Add a few sets next time this area appears.',
    MuscleVolumeStatus.overtrained =>
      'Reduce sets or keep the next session easier.',
    MuscleVolumeStatus.optimal => 'Keep this area about where it is.',
  };

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(label: 'Needs attention'),
          const SizedBox(height: AppSpace.xs),
          for (final m in items)
            ListRow(
              title: m.muscle,
              subtitle:
                  '${_fmtSets(m.effectiveSets)} sets · ${_nextStep(m.status)}',
              trailing: VolumeStatusText(status: m.status),
            ),
        ],
      ),
    );
  }
}

/// A region's group label ("Back") with its counts as plain text on the
/// right ("1 undertrained · 3 optimal").
class _RegionLabel extends StatelessWidget {
  final String region;
  final List<WeeklyMuscleVolume> muscles;
  const _RegionLabel({required this.region, required this.muscles});

  @override
  Widget build(BuildContext context) {
    final under = muscles
        .where((m) => m.status == MuscleVolumeStatus.undertrained)
        .length;
    final over = muscles
        .where((m) => m.status == MuscleVolumeStatus.overtrained)
        .length;
    final optimal = muscles.length - under - over;

    final parts = <String>[
      if (over > 0) '$over overtrained',
      if (under > 0) '$under undertrained',
      '$optimal optimal',
    ];

    return GroupLabel(
      region,
      trailing: Text(parts.join(' · '), style: context.type.meta),
    );
  }
}

class _MuscleRow extends StatelessWidget {
  final WeeklyMuscleVolume volume;
  final String period;
  const _MuscleRow({required this.volume, required this.period});

  @override
  Widget build(BuildContext context) {
    final count = _fmtSets(volume.effectiveSets);
    final style = VolumeStatusStyle.of(volume.status, context.colors);
    return Semantics(
      label: '${volume.muscle}, $count sets $period, ${style.label}.',
      child: ListRow(
        title: volume.muscle,
        subtitle: '$count sets $period',
        trailing: VolumeStatusText(status: volume.status),
        chevron: true,
        onTap: () => _showDetailSheet(context, volume, period),
      ),
    );
  }
}

void _showDetailSheet(
  BuildContext context,
  WeeklyMuscleVolume volume,
  String period,
) {
  final String guidance = switch (volume.status) {
    MuscleVolumeStatus.undertrained =>
      'Add a few effective sets if this muscle is a priority this week.',
    MuscleVolumeStatus.optimal => 'Keep this area about where it is.',
    MuscleVolumeStatus.overtrained =>
      'Pull back or give this area more recovery.',
  };
  showAppSheet<void>(
    context,
    builder: (ctx) {
      final t = ctx.type;
      final c = ctx.colors;
      final style = VolumeStatusStyle.of(volume.status, c);
      return AppSheet(
        title: volume.muscle,
        subtitle: '${_fmtSets(volume.effectiveSets)} sets $period',
        trailing: VolumeStatusText(status: volume.status),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(guidance, style: t.body),
            const SizedBox(height: AppSpace.xl),
            Text('Your week vs healthy range', style: t.meta),
            const SizedBox(height: AppSpace.md),
            _RangeBar(
              volume: volume,
              flagColor: style.flagged ? style.color : null,
            ),
            const SizedBox(height: AppSpace.xl),
            Text(
              'Primary muscles count more than secondary muscles.',
              style: t.meta,
            ),
            const SizedBox(height: AppSpace.xs),
            Text('Very easy sets count less.', style: t.meta),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Circuit rounds count each completed exercise inside the circuit.',
              style: t.meta,
            ),
          ],
        ),
      );
    },
  );
}

/// Simple three-zone "Low / Good / High" range bar (design.md §4.8). Never
/// labels the underlying MV/MEV/MAV/MRV thresholds.
class _RangeBar extends StatelessWidget {
  final WeeklyMuscleVolume volume;
  final Color? flagColor;
  const _RangeBar({required this.volume, this.flagColor});

  @override
  Widget build(BuildContext context) {
    final landmark = volume.landmark;
    final maxScale = (landmark.mrv * 1.3).clamp(
      landmark.mrv + 1,
      double.infinity,
    );
    return RangeBar(
      value: volume.effectiveSets,
      low: landmark.mev,
      high: landmark.mrv,
      max: maxScale.toDouble(),
      color: flagColor,
      labels: const ('Low', 'Good', 'High'),
    );
  }
}
