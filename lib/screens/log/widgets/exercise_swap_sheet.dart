import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../providers/database_provider.dart';
import '../../../widgets/ui/ui.dart';

class ExerciseSwapSheet extends ConsumerStatefulWidget {
  final int exerciseId;
  final String exerciseName;
  final void Function(Exercise) onVariationSelected;
  final VoidCallback onOtherExercise;

  const ExerciseSwapSheet({
    super.key,
    required this.exerciseId,
    required this.exerciseName,
    required this.onVariationSelected,
    required this.onOtherExercise,
  });

  @override
  ConsumerState<ExerciseSwapSheet> createState() => _ExerciseSwapSheetState();
}

class _ExerciseSwapSheetState extends ConsumerState<ExerciseSwapSheet> {
  List<Exercise> _variations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadVariations();
  }

  Future<void> _loadVariations() async {
    final variations = await ref
        .read(databaseProvider)
        .exerciseVariationsDao
        .getVariations(widget.exerciseId);
    if (mounted) {
      setState(() {
        _variations = variations;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppSheet(
      title: 'Swap exercise',
      subtitle: 'Similar movements for ${widget.exerciseName}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupLabel('Variations'),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_variations.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: AppSpace.sm,
              ),
              child: Text('No variations saved yet.', style: t.meta),
            )
          else
            for (final variation in _variations)
              ListRow(
                icon: Icons.swap_horiz_rounded,
                title: variation.name,
                subtitle: variation.mode.shortLabel,
                onTap: () => widget.onVariationSelected(variation),
              ),
          const SizedBox(height: AppSpace.sm),
          const Divider(),
          const SizedBox(height: AppSpace.sm),
          ListRow(
            icon: Icons.search_rounded,
            iconActive: true,
            title: 'Other exercise…',
            subtitle: 'Search the library, optionally save it as a variation',
            onTap: widget.onOtherExercise,
          ),
        ],
      ),
    );
  }
}
