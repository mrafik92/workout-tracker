import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../models/exercise_muscle_seed.dart';
import '../../../providers/database_provider.dart';
import '../../../providers/exercise_providers.dart';
import '../../../utils/constants.dart';
import '../../../utils/exercise_deduplicator.dart';
import '../../settings/widgets/muscle_assignment_sheet.dart';

import '../../../widgets/exercise_media.dart';
import '../../../widgets/ui/ui.dart';

class ExerciseLibrarySheet extends ConsumerStatefulWidget {
  final String title;
  final void Function(Exercise) onSelected;
  const ExerciseLibrarySheet({
    super.key,
    required this.title,
    required this.onSelected,
  });

  @override
  ConsumerState<ExerciseLibrarySheet> createState() =>
      _ExerciseLibrarySheetState();
}

class _ExerciseLibrarySheetState extends ConsumerState<ExerciseLibrarySheet> {
  String _query = '';
  List<Exercise> _all = [];
  Map<int, List<ExerciseMuscle>> _muscleMap = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // One-shot fetches (not a reactive `.watch()`/StreamProvider): this
    // sheet is short-lived, so there's no need to keep a live Drift stream
    // subscription open for the athlete's whole exercise-picking flow.
    final dao = ref.read(databaseProvider).exercisesDao;
    Future.wait([dao.getAllExercises(), dao.getAllMuscleAssignmentMap()]).then((
      results,
    ) {
      if (mounted) {
        setState(() {
          _all = results[0] as List<Exercise>;
          _muscleMap = results[1] as Map<int, List<ExerciseMuscle>>;
          _loading = false;
        });
      }
    });
  }

  List<Exercise> get _filtered {
    if (_query.isEmpty) return _all;
    return _all.where((e) => matchesExerciseSearch(e.name, _query)).toList();
  }

  Future<void> _createAndSelect(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return;

    final assignments = await showMuscleAssignmentSheet(
      context,
      initial: const [],
    );
    if (assignments == null || !mounted) return;

    final primary = assignments
        .where((m) => m.role == ExerciseMuscleRole.primary)
        .map((m) => m.muscle)
        .firstOrNull;
    final category =
        (primary != null ? regionForMuscle(primary) : null) ??
        primary ??
        'Other';

    final db = ref.read(databaseProvider);
    final id = await db.exercisesDao.insertExercise(
      ExercisesCompanion(name: Value(name), category: Value(category)),
    );
    if (assignments.isNotEmpty) {
      await db.exercisesDao.setMusclesForExercise(id, assignments);
    }
    ref.invalidate(exercisesProvider);
    ref.invalidate(exerciseMuscleMapProvider);
    final created = (await db.exercisesDao.getAllExercises()).firstWhere(
      (e) => e.id == id,
    );
    if (mounted) widget.onSelected(created);
  }

  bool _isUnmapped(Exercise ex, Map<int, List<ExerciseMuscle>> muscleMap) {
    if (kDefaultCardioExerciseNames.contains(ex.name)) return false;
    if (ex.muscleNeedsReview) return true;
    final assignments = muscleMap[ex.id] ?? const [];
    return !assignments.any((m) => m.role == kMuscleRolePrimary);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final showCreate =
        _query.isNotEmpty &&
        filtered.every((e) => e.name.toLowerCase() != _query.toLowerCase());
    final muscleMap = _muscleMap;

    return AppSheet(
      title: widget.title,
      scrollableChild: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            style: context.type.body,
            decoration: const InputDecoration(
              hintText: 'Search exercises',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    itemCount: filtered.length + (showCreate ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (showCreate && i == 0) {
                        return ListRow(
                          icon: Icons.add_rounded,
                          iconActive: true,
                          title: 'Create "$_query"',
                          subtitle: 'Add to exercise library',
                          chevron: false,
                          onTap: () => _createAndSelect(_query),
                        );
                      }
                      final ex = filtered[i - (showCreate ? 1 : 0)];
                      final unmapped = _isUnmapped(ex, muscleMap);
                      return Semantics(
                        hint: unmapped
                            ? 'This exercise will not count toward muscle '
                                  'volume until assigned.'
                            : null,
                        child: ListRow(
                          leading: ExerciseMedia.thumbnail(exercise: ex),
                          title: ex.name,
                          subtitle: unmapped
                              ? '${ex.mode.shortLabel} · muscles not set'
                              : ex.mode.shortLabel,
                          chevron: false,
                          onTap: () => widget.onSelected(ex),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
