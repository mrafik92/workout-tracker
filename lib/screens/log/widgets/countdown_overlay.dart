import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// The "3, 2, 1, Go" before a circuit set on autopilot. A flat `sheet`
/// surface over the workout list: what is next, then a large ring with the
/// seconds in `stat`. "Go" is `success`.
class CountdownOverlay extends StatelessWidget {
  final int secondsLeft;
  final String exerciseName;
  final String setLabel;
  final String? circuitNextLabel;

  /// Length of the countdown, for the ring.
  static const _total = 3;

  const CountdownOverlay({
    super.key,
    required this.secondsLeft,
    required this.exerciseName,
    required this.setLabel,
    this.circuitNextLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final isGo = secondsLeft <= 0;
    return Positioned.fill(
      child: ColoredBox(
        color: c.sheetSurface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('AUTOPILOT', style: t.eyebrow),
              const SizedBox(height: AppSpace.sm),
              Text(exerciseName, style: t.title, textAlign: TextAlign.center),
              const SizedBox(height: AppSpace.xs),
              Text(
                [setLabel, ?circuitNextLabel].join(' · '),
                style: t.meta,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpace.xl * 2),
              RingTimer.large(
                progress: isGo ? 0 : secondsLeft / _total,
                label: isGo ? 'Go' : '$secondsLeft',
                color: isGo ? c.success : null,
              ),
              const SizedBox(height: AppSpace.xl),
              Text(isGo ? 'Starting' : 'Get ready', style: t.meta),
            ],
          ),
        ),
      ),
    );
  }
}
