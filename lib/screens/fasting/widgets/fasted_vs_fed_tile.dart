import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../providers/fasted_training_providers.dart';
import '../../../widgets/ui/ui.dart';

/// The Fasting screen's fasted-vs-fed stat (fasting spec §5.4): the average
/// change in volume of fasted sessions against fed ones, "−4 %" over
/// "Fasted vol.", with the number of fasted sessions under it. Below the
/// minimums (or with no data yet) it reads "Not enough fasted sessions to
/// compare yet." It is a number and nothing more, so the value keeps the
/// text colour whichever way it points.
class FastedVsFedTile extends StatelessWidget {
  const FastedVsFedTile({super.key, required this.result, this.onTap});

  /// From `fastedVsFedProvider`; null while loading.
  final FastedVsFed? result;
  final VoidCallback? onTap;

  static const notEnoughText = 'Not enough fasted sessions to compare yet.';

  @override
  Widget build(BuildContext context) {
    final r = result;
    final change = r?.volumeChange;
    final t = context.type;
    return StatTile(
      icon: Icons.fitness_center_rounded,
      title: 'Fasted vs fed',
      value: change == null ? '–' : fastedVolumeChangeText(change),
      label: 'Fasted vol.',
      status: Text(
        change == null
            ? notEnoughText
            : r!.fastedSessions == 1
            ? '1 fasted session'
            : '${r.fastedSessions} fasted sessions',
        // The fallback line wraps instead of being cut.
        maxLines: 3,
        style: t.meta,
      ),
      onTap: onTap,
    );
  }
}
