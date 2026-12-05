import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:image_picker/image_picker.dart';
import '../../data/exercise_motions.dart';
import '../../database/app_database.dart';
import '../../database/daos/exercises_dao.dart' show ExerciseDeleteOutcome;
import '../../models/exercise_muscle_seed.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/challenges_providers.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_media_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../providers/next_workout_provider.dart';
import '../../utils/constants.dart';
import '../../utils/exercise_deduplicator.dart';
import '../../widgets/exercise_media.dart';
import '../../widgets/ui/ui.dart';
import '../records/widgets/lift_picker_sheet.dart';
import 'widgets/exercise_figure_field.dart';
import 'widgets/exercise_library_row.dart';
import 'widgets/muscle_assignment_sheet.dart';

class ExerciseLibraryScreen extends ConsumerStatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  ConsumerState<ExerciseLibraryScreen> createState() =>
      _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends ConsumerState<ExerciseLibraryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _customOnly = false;
  bool _showArchived = false;

  static const _needsReviewGroup = 'Needs review';
  static const _untrackedGroup = 'Cardio / Untracked';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _query = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Groups exercises: "Needs review" first (design.md §5.4), then by
  // primary muscle (region order, per kMusclesByRegion), then exercises
  // with no active primary assignment ("Cardio / Untracked") last.
  Map<String, List<Exercise>> _group(
    List<Exercise> exercises,
    Map<int, List<ExerciseMuscle>> muscleMap,
  ) {
    final filtered = _query.isEmpty
        ? exercises
        : exercises
              .where((e) => matchesExerciseSearch(e.name, _query))
              .toList();

    final Map<String, List<Exercise>> grouped = {};
    for (final e in filtered) {
      String key;
      if (e.muscleNeedsReview) {
        key = _needsReviewGroup;
      } else {
        final rows = muscleMap[e.id] ?? const <ExerciseMuscle>[];
        final primary = rows
            .where((m) => m.role == kMuscleRolePrimary)
            .map((m) => m.muscle)
            .firstOrNull;
        key = primary ?? _untrackedGroup;
      }
      (grouped[key] ??= []).add(e);
    }
    return grouped;
  }

  Future<void> _showExerciseDialog({
    Exercise? existing,
    required List<Exercise> all,
    required Map<int, List<ExerciseMuscle>> muscleMap,
  }) async {
    final initialAssignments = existing != null
        ? (muscleMap[existing.id] ?? const <ExerciseMuscle>[])
              .map(
                (m) => ExerciseMuscleSeed(
                  m.muscle,
                  m.role == kMuscleRolePrimary
                      ? ExerciseMuscleRole.primary
                      : ExerciseMuscleRole.secondary,
                ),
              )
              .toList()
        : <ExerciseMuscleSeed>[];

    final nameController = TextEditingController(text: existing?.name ?? '')
      ..selection = TextSelection.collapsed(offset: existing?.name.length ?? 0);
    ExerciseTrackingMode trackingMode =
        existing?.mode ?? ExerciseTrackingMode.weightedReps;
    List<ExerciseMuscleSeed> assignments = List.from(initialAssignments);
    // How it moves (schema v29). Only custom exercises choose; a picked
    // picture is copied into the media store on save.
    final custom = existing == null || existing.canonicalKey == null;
    String? movesLike = existing?.motionKey;
    String? pickedPath;
    var dropPicture = false;

    await showAppSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = ctx.colors;
          final t = ctx.type;
          final primarySeed = assignments
              .where((a) => a.role == ExerciseMuscleRole.primary)
              .firstOrNull;
          final secondarySeeds = assignments
              .where((a) => a.role == ExerciseMuscleRole.secondary)
              .toList();
          final needsReview = existing != null && existing.muscleNeedsReview;

          Future<void> save() async {
            final primary = primarySeed!;
            final name = nameController.text.trim();
            final derivedCategory =
                regionForMuscle(primary.muscle) ?? primary.muscle;
            final dao = ref.read(databaseProvider).exercisesDao;
            int exerciseId;
            if (existing == null) {
              exerciseId = await dao.insertExercise(
                ExercisesCompanion(
                  name: Value(name),
                  category: Value(derivedCategory),
                  isTimed: Value(trackingMode == ExerciseTrackingMode.timed),
                  trackingMode: Value(trackingMode.dbValue),
                ),
              );
            } else {
              await dao.updateExercise(
                ExercisesCompanion(
                  id: Value(existing.id),
                  name: Value(name),
                  category: Value(derivedCategory),
                  isTimed: Value(trackingMode == ExerciseTrackingMode.timed),
                  trackingMode: Value(trackingMode.dbValue),
                ),
              );
              exerciseId = existing.id;
            }
            await dao.setMusclesForExercise(exerciseId, assignments);
            if (custom) {
              final old = existing?.mediaFile;
              var media = dropPicture ? null : old;
              if (pickedPath != null) {
                final store = await ref.read(exerciseMediaStoreProvider.future);
                final saved = await dao.getExercise(exerciseId);
                media = await store.import(pickedPath!, saved!.syncId);
              }
              if (old != null && media != old) {
                final store = await ref.read(exerciseMediaStoreProvider.future);
                await store.delete(old);
              }
              await dao.setExerciseMedia(
                exerciseId,
                motionKey: Value(movesLike),
                mediaFile: Value(media),
              );
            }
            if (ctx.mounted) Navigator.pop(ctx);
          }

          final keptPicture = dropPicture ? null : existing?.mediaFile;
          final movesLikeName = movesLike == null
              ? null
              : all
                        .where((e) => e.canonicalKey == movesLike)
                        .firstOrNull
                        ?.name ??
                    movesLike;

          Future<void> pickMovesLike() async {
            FocusManager.instance.primaryFocus?.unfocus();
            final catalog = [
              for (final e in all)
                if (e.canonicalKey != null &&
                    !e.deprecated &&
                    motionForKey(e.canonicalKey) != null)
                  e,
            ];
            final picked = await showAppSheet<Exercise>(
              ctx,
              builder: (_) => LiftPickerSheet(
                title: 'Moves like',
                search: (q) => [
                  for (final e in catalog)
                    if (matchesExerciseSearch(e.name, q)) e,
                ],
                subtitleFor: (e) => e.category,
                goalFor: (_) => null,
                addMarker: false,
              ),
            );
            if (picked != null) {
              setSheetState(() => movesLike = picked.canonicalKey);
            }
          }

          Future<void> attachPicture() async {
            FocusManager.instance.primaryFocus?.unfocus();
            try {
              final file = await ImagePicker().pickImage(
                source: ImageSource.gallery,
              );
              if (file != null) setSheetState(() => pickedPath = file.path);
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Could not open your photos: $e')),
                );
              }
            }
          }

          Future<void> removePicture() async {
            final ok = await showAppConfirm(
              ctx,
              title: 'Remove picture?',
              message: 'The exercise will show its figure instead.',
              confirmLabel: 'Remove',
              destructive: true,
            );
            if (ok == true) {
              setSheetState(() {
                pickedPath = null;
                dropPicture = true;
              });
            }
          }

          return AppSheet(
            title: existing == null ? 'New exercise' : 'Edit exercise',
            primary: ValueListenableBuilder(
              valueListenable: nameController,
              builder: (_, value, child) => PrimaryButton(
                label: primarySeed == null
                    ? 'Assign a primary muscle to save'
                    : 'Save',
                onPressed:
                    (nameController.text.trim().isEmpty || primarySeed == null)
                    ? null
                    : save,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.lg,
              children: [
                ExerciseFigureField(
                  custom: custom,
                  preview: ExerciseMedia.raw(
                    label: nameController.text,
                    motionKey: custom ? movesLike : existing.canonicalKey,
                    mediaFile: keptPicture,
                    file: pickedPath == null ? null : File(pickedPath!),
                  ),
                  movesLikeName: movesLikeName,
                  hasPicture: pickedPath != null || keptPicture != null,
                  onPickMovesLike: pickMovesLike,
                  onClearMovesLike: () => setSheetState(() => movesLike = null),
                  onAttachPicture: attachPicture,
                  onRemovePicture: removePicture,
                ),
                LabeledField(
                  label: 'Name',
                  child: TextField(
                    controller: nameController,
                    autofocus: existing == null,
                    style: t.body,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Exercise name',
                    ),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                ),
                LabeledField(
                  label: 'Muscles worked',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.sm,
                    children: [
                      if (needsReview)
                        Text(
                          'This exercise needs review. Confirm the muscles '
                          'it works.',
                          style: t.body.copyWith(color: c.textMuted),
                        ),
                      if (primarySeed == null)
                        Text(
                          needsReview
                              ? 'No muscles assigned yet.'
                              : 'Pick 1 primary muscle and any secondary '
                                    'muscles.',
                          style: t.body.copyWith(color: c.textMuted),
                        )
                      else
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: primarySeed.muscle),
                              TextSpan(
                                text: ' primary',
                                style: TextStyle(color: c.textMuted),
                              ),
                              if (secondarySeeds.isNotEmpty) ...[
                                TextSpan(
                                  text: ' · ',
                                  style: TextStyle(color: c.textMuted),
                                ),
                                TextSpan(
                                  text: secondarySeeds
                                      .map((s) => s.muscle)
                                      .join(', '),
                                ),
                                TextSpan(
                                  text: ' secondary',
                                  style: TextStyle(color: c.textMuted),
                                ),
                              ],
                            ],
                          ),
                          style: t.body,
                        ),
                      SecondaryButton(
                        label: assignments.isEmpty
                            ? 'Assign muscles'
                            : 'Edit muscles',
                        icon: Icons.tune_rounded,
                        onPressed: () async {
                          // Unfocus the Name field itself, not the sheet's
                          // scope: the scope remembers its focused child and
                          // hands focus (and the keyboard) back to it when
                          // the picker pops (#23).
                          FocusManager.instance.primaryFocus?.unfocus();
                          final result = await showMuscleAssignmentSheet(
                            ctx,
                            initial: assignments,
                          );
                          if (result != null) {
                            setSheetState(() => assignments = result);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                LabeledField(
                  label: 'Tracking mode',
                  child: Segmented<ExerciseTrackingMode>(
                    options: [
                      for (final m in ExerciseTrackingMode.values)
                        SegmentOption(m, m.shortLabel),
                    ],
                    selected: trackingMode,
                    onChanged: (m) => setSheetState(() => trackingMode = m),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(Exercise exercise) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete exercise?',
      message:
          'Remove "${exercise.name}" from the library? '
          'If it has logged workout history, it will be archived instead '
          'and your logs will be kept.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await ref
          .read(databaseProvider)
          .exercisesDao
          .deleteOrArchiveExercise(exercise.id);
      final message = outcome == ExerciseDeleteOutcome.hardDeleted
          ? 'Deleted "${exercise.name}"'
          : '"${exercise.name}" archived. It has workout history, so '
                'your logs are kept.';
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not delete "${exercise.name}": $e')),
      );
    }
  }

  Future<void> _startMergeFlow(
    Exercise source,
    List<Exercise> allIncludingArchived,
  ) async {
    final candidates = allIncludingArchived
        .where((e) => e.id != source.id && !e.archived)
        .toList();

    final target = await showAppSheet<Exercise>(
      context,
      builder: (_) =>
          _MergeTargetPickerSheet(source: source, candidates: candidates),
    );
    if (target == null || !mounted) return;

    final dao = ref.read(databaseProvider).exercisesDao;
    final impact = await dao.previewMergeImpact(source.id);
    if (!mounted) return;

    final details = <String>[
      '${impact.setCount} logged workout set${impact.setCount == 1 ? '' : 's'}',
      if (impact.templateCount > 0)
        '${impact.templateCount} program / flash WOD entr${impact.templateCount == 1 ? 'y' : 'ies'}',
      if (impact.challengeCount > 0)
        '${impact.challengeCount} challenge${impact.challengeCount == 1 ? '' : 's'}',
      if (impact.noteCount > 0)
        '${impact.noteCount} note${impact.noteCount == 1 ? '' : 's'}',
    ];

    final confirmed = await showAppConfirm(
      context,
      title: 'Merge exercise?',
      content: _MergeImpact(
        source: source.name,
        target: target.name,
        details: details,
      ),
      confirmLabel: 'Merge',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final summary = await dao.mergeExerciseInto(
        sourceId: source.id,
        targetId: target.id,
      );
      ref.invalidate(nextWodProvider);
      ref.invalidate(progressiveOverloadProvider);
      ref.invalidate(weeklyMuscleVolumeProvider);
      ref.invalidate(activeChallengesProvider);
      ref.invalidate(completedChallengesProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Merged "${source.name}" into "${target.name}" (${summary.setCount} sets moved)',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Merge failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final allExercisesAsync = ref.watch(allExercisesIncludingArchivedProvider);
    final muscleMapAsync = ref.watch(exerciseMuscleMapProvider);
    final all = allExercisesAsync.valueOrNull;
    final activeCount = all?.where((e) => !e.archived).length;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: 'Exercise library',
            meta: activeCount == null
                ? null
                : '$activeCount exercise${activeCount == 1 ? '' : 's'}',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: TextField(
              controller: _searchController,
              style: context.type.body,
              decoration: InputDecoration(
                hintText: 'Search exercises',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        tooltip: 'Clear search',
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
              ),
            ),
          ),
          if (all != null) _buildFilters(all),
          const SizedBox(height: AppSpace.xs),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: allExercisesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text('Error: $e', style: context.type.meta)),
                data: (allExercises) =>
                    _buildList(allExercises, muscleMapAsync.valueOrNull ?? {}),
              ),
            ),
          ),
          if (all != null)
            ColoredBox(
              color: c.background,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    AppSpace.sm,
                    AppSpace.gutter,
                    AppSpace.lg,
                  ),
                  child: PrimaryButton(
                    label: 'New exercise',
                    icon: Icons.add_rounded,
                    onPressed: () => _showExerciseDialog(
                      all: all,
                      muscleMap: muscleMapAsync.valueOrNull ?? {},
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "Custom" and "Archived" filters as a row of [Choice]s. Hidden when the
  /// library has neither custom nor archived exercises.
  Widget _buildFilters(List<Exercise> all) {
    final customCount = all
        .where((e) => !e.archived && e.canonicalKey == null)
        .length;
    final archivedCount = all.where((e) => e.archived).length;
    if (customCount == 0 &&
        archivedCount == 0 &&
        !_customOnly &&
        !_showArchived) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.sm,
        AppSpace.gutter,
        0,
      ),
      child: Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          Choice(
            label: 'Custom · $customCount',
            selected: _customOnly,
            onSelected: (v) => setState(() => _customOnly = v),
          ),
          if (archivedCount > 0 || _showArchived)
            Choice(
              label: 'Archived · $archivedCount',
              selected: _showArchived,
              onSelected: (v) => setState(() => _showArchived = v),
            ),
        ],
      ),
    );
  }

  Widget _buildList(
    List<Exercise> allExercises,
    Map<int, List<ExerciseMuscle>> muscleMap,
  ) {
    final exercises = allExercises.where((e) {
      if (!_showArchived && e.archived) return false;
      if (_customOnly && e.canonicalKey != null) return false;
      return true;
    }).toList();
    final grouped = _group(exercises, muscleMap);
    if (grouped.isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.gutter,
          vertical: AppSpace.xl,
        ),
        children: [
          EmptyState(
            icon: Icons.search_rounded,
            title: _query.isEmpty
                ? 'No matching exercises.'
                : 'No results for "$_query"',
          ),
        ],
      );
    }
    // Sort groups: Needs review first, then region/muscle order
    // (kMuscleGroups), then Cardio / Untracked last.
    final groupOrder = [_needsReviewGroup, ...kMuscleGroups, _untrackedGroup];
    final categories = grouped.keys.toList()
      ..sort((a, b) {
        final ai = groupOrder.indexOf(a);
        final bi = groupOrder.indexOf(b);
        final ai2 = ai < 0 ? groupOrder.length : ai;
        final bi2 = bi < 0 ? groupOrder.length : bi;
        return ai2.compareTo(bi2);
      });

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        AppSpace.lg,
      ),
      itemCount: categories.length,
      itemBuilder: (_, i) {
        final cat = categories[i];
        final items = grouped[cat]!;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GroupLabel(
                cat,
                trailing: Text('${items.length}', style: context.type.meta),
              ),
              AppCard.rows(
                children: [
                  for (final exercise in items)
                    ExerciseLibraryRow(
                      exercise: exercise,
                      muscles:
                          muscleMap[exercise.id] ?? const <ExerciseMuscle>[],
                      onTap: () => _showExerciseDialog(
                        existing: exercise,
                        all: allExercises,
                        muscleMap: muscleMap,
                      ),
                      onMerge: () => _startMergeFlow(exercise, allExercises),
                      onLongPress: () => _confirmDelete(exercise),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Body of the merge confirmation: what moves from [source] to [target].
class _MergeImpact extends StatelessWidget {
  const _MergeImpact({
    required this.source,
    required this.target,
    required this.details,
  });

  final String source;
  final String target;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.md,
      children: [
        Text('Merge "$source" into "$target"?'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.xs,
          children: [
            for (final d in details)
              Text(d, style: t.body.copyWith(color: c.text)),
          ],
        ),
        Text(
          'All history and references will move to "$target", and '
          '"$source" will be removed.',
        ),
      ],
    );
  }
}

class _MergeTargetPickerSheet extends StatefulWidget {
  final Exercise source;
  final List<Exercise> candidates;

  const _MergeTargetPickerSheet({
    required this.source,
    required this.candidates,
  });

  @override
  State<_MergeTargetPickerSheet> createState() =>
      _MergeTargetPickerSheetState();
}

class _MergeTargetPickerSheetState extends State<_MergeTargetPickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final filtered = _query.isEmpty
        ? widget.candidates
        : widget.candidates
              .where((e) => matchesExerciseSearch(e.name, _query))
              .toList();

    return AppSheet(
      title: 'Merge "${widget.source.name}" into…',
      subtitle:
          'Pick the exercise that should receive all logged sets, WOD '
          'entries, challenges, and notes.',
      scrollableChild: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            autofocus: true,
            style: t.body,
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search target exercise',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching target exercises',
                      style: t.body.copyWith(color: c.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final item = filtered[i];
                      return ListRow(
                        title: item.name,
                        subtitle: [
                          item.mode.shortLabel,
                          if (item.canonicalKey == null) 'custom',
                        ].join(' · '),
                        chevron: false,
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
