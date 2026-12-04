import 'package:flutter/material.dart';
import '../../../widgets/ui/ui.dart';

/// A labelled number with − and + (sets, reps, duration) used when adding
/// an exercise mid-workout. `meta` label over a [ValueField] that carries
/// the stepper at its ends.
class ConfigStepper extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final void Function(int) onChanged;
  const ConfigStepper({super.key, required this.label, required this.value, required this.min, required this.max, required this.onChanged, this.step = 1});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: context.type.meta, textAlign: TextAlign.center),
      const SizedBox(height: AppSpace.xs),
      ValueField(
        value: '$value',
        semanticLabel: label,
        onDecrement: value > min ? () => onChanged((value - step).clamp(min, max)) : null,
        onIncrement: value < max ? () => onChanged((value + step).clamp(min, max)) : null,
      ),
    ]);
  }
}
