import 'package:flutter/material.dart';
import '../../../widgets/ui/ui.dart';
import '../session_formatters.dart';

/// The rest timer at the top of the workout: a [RingTimer] counting down,
/// "Rest" with what comes next ("Next: Barbell Row · set 3"), and "Skip".
class RestPill extends StatelessWidget {
  final int secondsLeft;
  final int totalSeconds;

  /// Title next to the ring ("Rest").
  final String currentLabel;

  /// What comes after the rest ("Next: Barbell Row · set 3"). Empty hides it.
  final String nextLabel;
  final VoidCallback onSkip;

  const RestPill({super.key,
    required this.secondsLeft,
    required this.totalSeconds,
    this.currentLabel = 'Rest',
    required this.nextLabel,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final progress = totalSeconds > 0 ? secondsLeft / totalSeconds : 0.0;

    return AppCard(
      child: Row(children: [
        RingTimer(progress: progress, label: fmtSec(secondsLeft)),
        const SizedBox(width: AppSpace.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(currentLabel, style: t.headline),
              if (nextLabel.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  nextLabel,
                  style: t.meta,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        TextAction(label: 'Skip', onPressed: onSkip),
      ]),
    );
  }
}
