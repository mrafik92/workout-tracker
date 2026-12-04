import 'package:flutter/material.dart';
import '../../../models/weight_suggestion.dart';
import '../../../widgets/ui/ui.dart';
import '../session_formatters.dart';

// ─── Shared leaves of the active session ─────────────────────────────────────────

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
