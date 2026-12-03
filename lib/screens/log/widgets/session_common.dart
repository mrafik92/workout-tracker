import 'package:flutter/material.dart';
import '../../../models/weight_suggestion.dart';
import '../../../widgets/ui/ui.dart';
import '../session_formatters.dart';

// ─── Shared leaf widgets for the active-session cards ───────────────────────────

/// One row of an exercise or circuit action menu ("Swap exercise",
/// "Remove"). Pass `colors.danger` as [color] for destructive rows.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const ActionTile({super.key, required this.icon, required this.label, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.text;
    return ListTile(
      leading: Icon(icon, color: color ?? c.textMuted, size: 20),
      title: Text(label, style: context.type.body.copyWith(color: fg)),
      onTap: onTap,
      minTileHeight: AppSpace.rowMin,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
    );
  }
}

/// The start / stop control under a timed set: "Start timer" before, the
/// running time and "Stop" while it runs, the logged time once stopped.
class TimedSetInput extends StatelessWidget {
  final bool running;
  final int elapsed;
  final bool stopped;
  final int target;
  final bool isCircuit;
  final VoidCallback onStart;
  final VoidCallback onStop;

  const TimedSetInput({super.key,
    required this.running, required this.elapsed, required this.stopped,
    required this.target, this.isCircuit = false,
    required this.onStart, required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    if (stopped) {
      return SizedBox(
        height: 48,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.check_rounded, color: c.success, size: 20),
          const SizedBox(width: AppSpace.sm),
          Text(fmtSec(elapsed), style: t.statSmall),
          const SizedBox(width: AppSpace.xs),
          Text('logged', style: t.meta),
        ]),
      );
    }
    if (running) {
      return Column(children: [
        Text(fmtSec(elapsed), style: t.stat),
        Text('Target ${fmtSec(target)}', style: t.meta),
        const SizedBox(height: AppSpace.md),
        SecondaryButton.destructive(
          label: 'Stop',
          icon: Icons.stop_rounded,
          onPressed: onStop,
        ),
      ]);
    }
    return SecondaryButton(
      label: isCircuit ? 'Start circuit · ${fmtSec(target)}' : 'Start timer · ${fmtSec(target)}',
      icon: Icons.play_arrow_rounded,
      onPressed: onStart,
    );
  }
}

/// The plain-text form of a progression suggestion, or null when there is
/// nothing to suggest: "Suggested: 80 kg × 8 · add weight".
String? suggestionText(WeightSuggestion suggestion) {
  if (suggestion.type == SuggestionType.noHistory) return null;
  final isTimed = suggestion.suggestedDurationSeconds != null;

  final String target;
  if (isTimed) {
    target = fmtSec(suggestion.suggestedDurationSeconds!);
  } else if (suggestion.suggestedKg != null &&
      suggestion.suggestedKg! > 0 &&
      suggestion.suggestedReps != null) {
    target = '${fmtW(suggestion.suggestedKg!)} kg × ${suggestion.suggestedReps}';
  } else if (suggestion.suggestedReps != null) {
    target = '${suggestion.suggestedReps} reps';
  } else if (suggestion.suggestedKg != null) {
    target = '${fmtW(suggestion.suggestedKg!)} kg';
  } else {
    target = '';
  }

  final hint = switch (suggestion.type) {
    SuggestionType.increase => isTimed ? 'go longer' : 'add weight',
    SuggestionType.increaseReps => 'add reps',
    SuggestionType.maintain => 'hold',
    SuggestionType.decrease => isTimed ? 'go shorter' : 'go lighter',
    SuggestionType.noHistory => '',
  };
  return target.isEmpty ? 'Suggested: $hint' : 'Suggested: $target · $hint';
}

/// The suggestion line under the set rows, in `accent` (data). Renders
/// nothing when there is no suggestion.
class SuggestionLine extends StatelessWidget {
  final WeightSuggestion suggestion;
  const SuggestionLine({super.key, required this.suggestion});

  @override
  Widget build(BuildContext context) {
    final text = suggestionText(suggestion);
    if (text == null) return const SizedBox.shrink();
    final c = context.colors;
    return Text(
      text,
      style: context.type.body.copyWith(
        color: c.accent,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
