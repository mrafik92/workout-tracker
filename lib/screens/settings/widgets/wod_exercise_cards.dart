import 'package:flutter/material.dart';

import '../../../database/app_database.dart';
import '../../../widgets/ui/ui.dart';
import 'program_widgets.dart';

/// One standalone exercise of a workout being built: drag handle, name and
/// its prescription as one muted line ("3 sets · 6–10 reps · RIR 2 ·
/// 90 s rest"), and a remove button. Tapping the card edits it.
class WodExerciseCard extends StatelessWidget {
  const WodExerciseCard({
    super.key,
    required this.templateExercise,
    required this.exercise,
    required this.dragIndex,
    required this.onEdit,
    required this.onRemove,
  });

  final WodTemplateExercise templateExercise;
  final Exercise exercise;

  /// Index in the workout's reorderable list.
  final int dragIndex;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppCard(
      onTap: onEdit,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.md,
        AppSpace.xs,
        AppSpace.md,
      ),
      child: Row(
        children: [
          DragHandle(index: dragIndex),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exercise.name,
                  style: t.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  prescriptionLine(templateExercise, exercise),
                  style: t.meta,
                ),
              ],
            ),
          ),
          IconAction.bare(
            icon: Icons.close_rounded,
            tooltip: 'Remove ${exercise.name}',
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// A circuit of a workout being built: drag handle, its name and settings
/// ("Circuit · 3 rounds · no rest between exercises · 90 s between
/// rounds"), edit and delete; then, after a hairline, one row per exercise
/// (target only: the circuit's rounds and rests apply) and "Add exercise".
class WodCircuitCard extends StatelessWidget {
  const WodCircuitCard({
    super.key,
    required this.group,
    required this.exercises,
    required this.exerciseMap,
    required this.dragIndex,
    required this.onEditCircuit,
    required this.onDeleteCircuit,
    required this.onAddExercise,
    required this.onEditExercise,
    required this.onRemoveExercise,
  });

  final WodExerciseGroup group;
  final List<WodTemplateExercise> exercises;
  final Map<int, Exercise> exerciseMap;
  final int dragIndex;
  final VoidCallback onEditCircuit;
  final VoidCallback onDeleteCircuit;
  final VoidCallback onAddExercise;
  final void Function(WodTemplateExercise, Exercise) onEditExercise;
  final ValueChanged<WodTemplateExercise> onRemoveExercise;

  /// Width of the drag handle: rows below line up with the circuit's name.
  static const double _indent = 40;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.md,
        AppSpace.xs,
        AppSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DragHandle(index: dragIndex),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      circuitName(group.name),
                      style: t.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text('Circuit · ${circuitLine(group)}', style: t.meta),
                  ],
                ),
              ),
              IconAction.bare(
                icon: Icons.tune_rounded,
                tooltip: 'Edit circuit',
                onPressed: onEditCircuit,
              ),
              IconAction.bare(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Delete circuit',
                onPressed: onDeleteCircuit,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          const Divider(indent: _indent, endIndent: AppSpace.md),
          for (final te in exercises)
            if (exerciseMap[te.exerciseId] case final exercise?)
              Padding(
                padding: const EdgeInsets.only(left: _indent),
                child: ListRow(
                  title: exercise.name,
                  subtitle: prescriptionLine(
                    te,
                    exercise,
                    sets: false,
                    rest: false,
                  ),
                  onTap: () => onEditExercise(te, exercise),
                  trailing: IconAction.bare(
                    icon: Icons.close_rounded,
                    tooltip: 'Remove ${exercise.name}',
                    onPressed: () => onRemoveExercise(te),
                  ),
                ),
              ),
          Padding(
            padding: const EdgeInsets.only(left: _indent - 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextAction(
                label: 'Add exercise to circuit',
                icon: Icons.add_rounded,
                onPressed: onAddExercise,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
