import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/home_providers.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../reports/progressive_overload_detail_screen.dart';

/// Train's progressive-overload tile in "This week": how many of this
/// week's lifts beat their previous session, and the change against week 1.
/// Lifts logged for the first time count as new, to beat next week.
/// The breakdown and the weekly trend live in the detail report, which the
/// whole tile opens.
class ProgressiveOverloadCard extends ConsumerWidget {
  const ProgressiveOverloadCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(progressiveOverloadProvider).valueOrNull;
    return ProgressiveOverloadTile(
      summary: summary,
      onTap: () => Navigator.of(
        context,
      ).push(glassRoute(const ProgressiveOverloadDetailScreen())),
    );
  }
}

/// The tile, data in. [summary] is null while it loads.
class ProgressiveOverloadTile extends StatelessWidget {
  const ProgressiveOverloadTile({super.key, required this.summary, this.onTap});

  final ProgressiveOverloadSummary? summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final total = s?.totalCompared ?? 0;
    final firstTime = s?.firstTimeCount ?? 0;
    final vsW1 = s?.vsWeek1Pct;

    final t = context.type;
    final (String value, String label, Widget? status) = switch (s) {
      null => ('—', 'This week', null),
      _ when total > 0 => (
        '${s.progressedCount} / $total',
        'Lifts progressed',
        vsW1 != null ? Delta.of(vsW1, suffix: '% vs week 1') : null,
      ),
      // Lifts logged for the first time: nothing to compare them with yet.
      _ when firstTime > 0 => (
        '$firstTime',
        firstTime == 1 ? 'New lift' : 'New lifts',
        Text('Beat them next week', style: t.meta),
      ),
      _ => ('0', 'Lifts logged', null),
    };

    return StatTile(
      icon: Icons.trending_up_rounded,
      title: 'Overload',
      value: value,
      label: label,
      status: status,
      onTap: onTap,
    );
  }
}
