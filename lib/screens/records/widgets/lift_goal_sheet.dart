import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// What the user did in a [LiftGoalSheet].
enum LiftGoalAction { save, remove }

/// The result of [showLiftGoalSheet]: the action and the raw text of the two
/// fields (the caller parses and validates them).
class LiftGoalResult {
  const LiftGoalResult(this.action, {this.weightText = '', this.repsText = ''});

  final LiftGoalAction action;
  final String weightText;
  final String repsText;
}

/// Opens the add / edit lift goal sheet. Returns null when dismissed.
Future<LiftGoalResult?> showLiftGoalSheet(
  BuildContext context, {
  required String exerciseName,
  String? currentPr,
  required String initialWeight,
  required String initialReps,
  bool canRemove = false,
}) {
  return showAppSheet<LiftGoalResult>(
    context,
    builder: (_) => LiftGoalSheet(
      exerciseName: exerciseName,
      currentPr: currentPr,
      initialWeight: initialWeight,
      initialReps: initialReps,
      canRemove: canRemove,
    ),
  );
}

/// Target weight and reps for one lift: two fields, "Save goal" pinned at
/// the bottom, and a red "Remove" in the title row when a goal exists.
/// Pops a [LiftGoalResult].
class LiftGoalSheet extends StatefulWidget {
  const LiftGoalSheet({
    super.key,
    required this.exerciseName,
    this.currentPr,
    required this.initialWeight,
    required this.initialReps,
    this.canRemove = false,
  });

  final String exerciseName;

  /// "PR 62.5 kg · Est. 1RM ~79.2 kg", shown under the exercise name.
  final String? currentPr;
  final String initialWeight;
  final String initialReps;

  /// Show "Remove" (the lift already has a goal).
  final bool canRemove;

  @override
  State<LiftGoalSheet> createState() => _LiftGoalSheetState();
}

class _LiftGoalSheetState extends State<LiftGoalSheet> {
  late final _weight = TextEditingController(text: widget.initialWeight);
  late final _reps = TextEditingController(text: widget.initialReps);

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(
    context,
    LiftGoalResult(
      LiftGoalAction.save,
      weightText: _weight.text,
      repsText: _reps.text,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return AppSheet(
      title: widget.canRemove ? 'Edit goal' : 'Set a goal',
      subtitle: [
        widget.exerciseName,
        if (widget.currentPr != null) widget.currentPr!,
      ].join(' · '),
      trailing: widget.canRemove
          ? TextAction(
              label: 'Remove',
              color: c.danger,
              onPressed: () => Navigator.pop(
                context,
                const LiftGoalResult(LiftGoalAction.remove),
              ),
            )
          : null,
      primary: PrimaryButton(label: 'Save goal', onPressed: _save),
      child: Row(
        spacing: AppSpace.md,
        children: [
          Expanded(
            child: LabeledField(
              label: 'Target weight',
              child: TextField(
                controller: _weight,
                autofocus: true,
                style: t.body,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(suffixText: 'kg'),
              ),
            ),
          ),
          Expanded(
            child: LabeledField(
              label: 'Target reps',
              child: TextField(
                controller: _reps,
                style: t.body,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(suffixText: 'reps'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
