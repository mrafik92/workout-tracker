// lib/screens/home/widgets/weekly_progress_card.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/weekly_progress_data.dart';
import '../../../providers/home_providers.dart';
import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';

/// "Volume this week": this week's tonnage against last week, the last
/// eight weeks as mini bars, and one line each for sessions and the
/// push / pull / legs split.
class WeeklyProgressCard extends ConsumerWidget {
  const WeeklyProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(weeklyProgressProvider);
    return async.when(
      loading: () => const AppCard(child: SizedBox(height: 120)),
      error: (_, _) => const SizedBox.shrink(),
      data: (data) => AppCard(child: WeeklyProgressBody(data: data)),
    );
  }
}

/// The card's content, data in.
class WeeklyProgressBody extends StatelessWidget {
  const WeeklyProgressBody({super.key, required this.data});

  final WeeklyProgressData data;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final delta = data.tonnageDeltaPct;
    final (value, unit) = _tonnage(data.tonnageKg);
    final weeks = data.sparkline;

    final sessions = [
      '${data.sessionCount} of ${data.plannedSessions} sessions',
      '${data.totalSets} sets',
      if (data.avgRir != null) 'RIR ${fmtRir(data.avgRir!)}',
    ].join(' · ');
    final split = [
      'Push ${_tonnageLabel(data.pushTonnageKg)}',
      'Pull ${_tonnageLabel(data.pullTonnageKg)}',
      'Legs ${_tonnageLabel(data.legsTonnageKg)}',
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.sm,
      children: [
        CardHeader(
          label: 'Volume this week',
          trailing: delta == null ? null : Delta.of(delta, suffix: '%'),
        ),
        StatBlock(
          value: value,
          unit: unit,
          caption: 'vs ${_tonnageLabel(data.lastWeekTonnageKg)} last week',
        ),
        if (weeks.isNotEmpty)
          MiniBars(
            values: weeks,
            dimmed: {for (var i = 0; i < weeks.length - 1; i++) i},
          ),
        Text(sessions, style: t.meta),
        Text(split, style: t.meta),
      ],
    );
  }
}

/// 18 400 kg → ("18.4", "t"); 850 kg → ("850", "kg").
(String, String) _tonnage(double kg) => kg >= 1000
    ? ((kg / 1000).toStringAsFixed(1), 't')
    : (kg.toStringAsFixed(0), 'kg');

String _tonnageLabel(double kg) {
  final (v, u) = _tonnage(kg);
  return '$v $u';
}
