import 'package:flutter/material.dart';

import '../../../database/app_database.dart';
import '../../../widgets/exercise_media.dart';
import '../../../widgets/ui/ui.dart';

/// Picks one lift from a searchable list ("Choose a lift for a goal",
/// "Add a lift to BW ratio"). Pops the chosen [Exercise].
///
/// The ranking is the caller's: [search] returns the exercises to show for
/// a query, in order. Each row shows [subtitleFor] under the name and, when
/// [goalFor] returns text, that goal as the row's value; otherwise a "+".
class LiftPickerSheet extends StatefulWidget {
  const LiftPickerSheet({
    super.key,
    required this.title,
    required this.search,
    required this.subtitleFor,
    required this.goalFor,
    this.addMarker = true,
  });

  final String title;
  final List<Exercise> Function(String query) search;
  final String Function(Exercise exercise) subtitleFor;
  final String? Function(Exercise exercise) goalFor;

  /// Show a "+" on rows without a goal (the pick adds the lift somewhere).
  final bool addMarker;

  @override
  State<LiftPickerSheet> createState() => _LiftPickerSheetState();
}

class _LiftPickerSheetState extends State<LiftPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final results = widget.search(_query);
    return AppSheet(
      title: widget.title,
      scrollableChild: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            style: t.body,
            decoration: const InputDecoration(
              hintText: 'Search exercises',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: results.isEmpty
                ? Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xl),
                      child: Text(
                        'No exercises match "$_query"',
                        style: t.meta,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    itemCount: results.length,
                    itemBuilder: (context, i) {
                      final ex = results[i];
                      final goal = widget.goalFor(ex);
                      return ListRow(
                        leading: ExerciseMedia.thumbnail(exercise: ex),
                        title: ex.name,
                        subtitle: widget.subtitleFor(ex),
                        value: goal,
                        trailing: goal == null && widget.addMarker
                            ? Icon(Icons.add_rounded, size: 20, color: c.accent)
                            : null,
                        chevron: false,
                        onTap: () => Navigator.pop(context, ex),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
