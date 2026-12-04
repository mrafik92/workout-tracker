import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../database/daos/sessions_dao.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../models/personal_record_entry.dart';
import '../../models/weight_history_point.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../providers/session_providers.dart';
import '../../providers/user_profile_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../history/session_detail_screen.dart';
import 'exercise_history_screen.dart';
import 'widgets/lift_goal_card.dart';
import 'widgets/lift_goal_sheet.dart';
import 'widgets/lift_picker_sheet.dart';
import 'widgets/lift_record_row.dart';
import 'widgets/milestone_card.dart';
import 'widgets/records_format.dart';
import 'widgets/session_log.dart';

class PersonalRecordsScreen extends ConsumerStatefulWidget {
  const PersonalRecordsScreen({super.key});

  @override
  ConsumerState<PersonalRecordsScreen> createState() =>
      _PersonalRecordsScreenState();
}

class _PersonalRecordsScreenState extends ConsumerState<PersonalRecordsScreen> {
  // 0 = Goals, 1 = BW ratio (milestones), 2 = All lifts, 3 = Log
  int _selectedSegment = 0;
  String _selectedRegion = 'All';
  String _searchQuery = '';

  static const _regions = [
    'All',
    'Chest',
    'Back',
    'Legs',
    'Shoulders',
    'Arms',
    'Core',
  ];

  String _primaryMuscleFor(
    int exerciseId,
    String exerciseName,
    String category,
    Map<int, List<ExerciseMuscle>> muscleMap,
  ) {
    final rows = muscleMap[exerciseId] ?? const [];
    final primaryRow = rows
        .where((r) => r.role == kMuscleRolePrimary)
        .firstOrNull;
    if (primaryRow != null) return primaryRow.muscle;

    final inferred = inferMusclesForExercise(
      Exercise(
        id: exerciseId,
        name: exerciseName,
        category: category,
        isTimed: false,
        trackingMode: 'weighted_reps',
        archived: false,
        deprecated: false,
        muscleNeedsReview: false,
        syncId: '',
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      ),
    );
    if (inferred.isNotEmpty) return inferred.first.muscle;
    return category.isEmpty ? 'Other' : category;
  }

  String _regionFor(
    int exerciseId,
    String exerciseName,
    String category,
    Map<int, List<ExerciseMuscle>> muscleMap,
  ) {
    final primary = _primaryMuscleFor(
      exerciseId,
      exerciseName,
      category,
      muscleMap,
    );
    final region = regionForMuscle(primary);
    if (region != null) return region;
    if (category.toLowerCase() == 'cardio' ||
        kDefaultCardioExerciseNames.any(
          (c) => c.toLowerCase() == exerciseName.toLowerCase(),
        )) {
      return 'Conditioning';
    }
    return 'Other';
  }

  /// Smart search ranking:
  ///  - Tier 0: Exact match or singular/plural match ("squat" / "squats")
  ///  - Tier 1: Name starts with query ("squa" -> "Squats" before "Bulgarian Split Squat")
  ///  - Tier 2: A word in the name starts with query, shorter names & logged PRs first
  ///  - Tier 3: Multi-token / substring match in name or primary muscle
  List<Exercise> _smartFilterAndRankExercises({
    required List<Exercise> exercises,
    required String query,
    required Map<int, PersonalRecordEntry> prMap,
    required Map<int, List<ExerciseMuscle>> muscleMap,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      final copy = List<Exercise>.from(exercises);
      copy.sort((a, b) {
        final aHasPr = prMap.containsKey(a.id) ? 0 : 1;
        final bHasPr = prMap.containsKey(b.id) ? 0 : 1;
        if (aHasPr != bHasPr) return aHasPr.compareTo(bHasPr);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return copy;
    }

    final qTokens = q
        .split(RegExp(r'[\s\-_]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final qSingular = q.endsWith('s') && q.length > 3
        ? q.substring(0, q.length - 1)
        : q;

    int? scoreFor(Exercise ex) {
      final name = ex.name.trim().toLowerCase();
      final nameSingular = name.endsWith('s') && name.length > 3
          ? name.substring(0, name.length - 1)
          : name;
      final words = name
          .split(RegExp(r'[\s\-_()]+'))
          .where((w) => w.isNotEmpty)
          .toList();
      final muscle = _primaryMuscleFor(
        ex.id,
        ex.name,
        ex.category,
        muscleMap,
      ).toLowerCase();

      // Exact or singular/plural match
      if (name == q || nameSingular == qSingular) return 0;

      // Full name starts with query (e.g. "squa" -> "Squats")
      if (name.startsWith(q) || nameSingular.startsWith(qSingular)) {
        // Prefer single-word / shorter names first ("Squats" before "Squat Jump")
        return 10 + words.length;
      }

      // First word equals query
      if (words.isNotEmpty && (words.first == q || words.first == qSingular)) {
        return 25 + words.length;
      }

      // Any word starts with query, and all tokens match
      final allTokensMatch = qTokens.every(
        (t) => name.contains(t) || muscle.contains(t),
      );
      if (!allTokensMatch) return null;

      final wordStartsIdx = words.indexWhere(
        (w) => w.startsWith(q) || w.startsWith(qSingular),
      );
      if (wordStartsIdx != -1) {
        // Fewer words & earlier word position rank higher
        return 50 + words.length * 3 + wordStartsIdx;
      }

      // Substring / multi-token match
      return 200 + name.length;
    }

    final scored = <({Exercise ex, int score})>[];
    for (final ex in exercises) {
      final s = scoreFor(ex);
      if (s != null) {
        scored.add((ex: ex, score: s));
      }
    }

    scored.sort((a, b) {
      final cmp = a.score.compareTo(b.score);
      if (cmp != 0) return cmp;
      final aHasPr = prMap.containsKey(a.ex.id) ? 0 : 1;
      final bHasPr = prMap.containsKey(b.ex.id) ? 0 : 1;
      if (aHasPr != bHasPr) return aHasPr.compareTo(bHasPr);
      final lenCmp = a.ex.name.length.compareTo(b.ex.name.length);
      if (lenCmp != 0) return lenCmp;
      return a.ex.name.toLowerCase().compareTo(b.ex.name.toLowerCase());
    });

    return [for (final item in scored) item.ex];
  }

  // ── Sheets ────────────────────────────────────────────────────────────────

  Future<void> _promptGoalForExercise(
    BuildContext context, {
    required int exerciseId,
    required String exerciseName,
    PersonalRecordEntry? existingPr,
    ExerciseLiftGoal? existingGoal,
  }) async {
    final defaultWeight =
        existingGoal?.targetWeightKg ??
        (existingPr != null && existingPr.maxWeightKg > 0
            ? ((existingPr.maxWeightKg + 5.0) * 2).round() / 2.0
            : 60.0);
    final defaultReps = existingGoal?.targetReps ?? 5;

    final result = await showLiftGoalSheet(
      context,
      exerciseName: exerciseName,
      currentPr: existingPr != null && existingPr.maxWeightKg > 0
          ? 'PR ${fmtKg(existingPr.maxWeightKg)} kg · '
                'Est. 1RM ~${fmtKg(existingPr.estimatedOneRm)} kg'
          : null,
      initialWeight: fmtKg(defaultWeight),
      initialReps: '$defaultReps',
      canRemove: existingGoal != null,
    );
    if (result == null) return;

    if (result.action == LiftGoalAction.remove) {
      await removeExerciseLiftGoal(exerciseId);
      ref.invalidate(exerciseGoalsProvider);
    } else {
      final w = double.tryParse(result.weightText.replaceAll(',', '.'));
      final r = (int.tryParse(result.repsText.trim()) ?? 5).clamp(1, 50);
      if (w != null && w > 0) {
        await saveExerciseLiftGoal(
          exerciseId: exerciseId,
          targetWeightKg: w,
          targetReps: r,
        );
        ref.invalidate(exerciseGoalsProvider);
      }
    }
  }

  Future<void> _showPickExerciseSheet(
    BuildContext context, {
    required String title,
    required List<Exercise> allExercises,
    required Map<int, PersonalRecordEntry> prMap,
    required Map<int, ExerciseLiftGoal> goalsMap,
    required Map<int, List<ExerciseMuscle>> muscleMap,
    required Future<void> Function(Exercise chosen) onChosen,
  }) async {
    // Only non-archived, non-timed, non-cardio exercises
    final weighted = allExercises
        .where(
          (e) =>
              !e.archived &&
              !e.isTimed &&
              !kDefaultCardioExerciseNames.any(
                (c) => c.toLowerCase() == e.name.toLowerCase(),
              ),
        )
        .toList();

    final chosen = await showAppSheet<Exercise>(
      context,
      builder: (_) => LiftPickerSheet(
        title: title,
        search: (query) => _smartFilterAndRankExercises(
          exercises: weighted,
          query: query,
          prMap: prMap,
          muscleMap: muscleMap,
        ),
        subtitleFor: (ex) {
          final primary = _primaryMuscleFor(
            ex.id,
            ex.name,
            ex.category,
            muscleMap,
          );
          final pr = prMap[ex.id];
          return pr != null
              ? '$primary · PR ${fmtKg(pr.maxWeightKg)} kg · '
                    'Est. 1RM ~${fmtKg(pr.estimatedOneRm)} kg'
              : primary;
        },
        goalFor: (ex) {
          final g = goalsMap[ex.id];
          return g == null
              ? null
              : 'Goal ${fmtKg(g.targetWeightKg)} × ${g.targetReps}';
        },
      ),
    );

    if (chosen != null && context.mounted) {
      await onChosen(chosen);
    }
  }

  Future<void> _confirmDeleteRecord(PersonalRecordEntry record) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete PR?',
      message:
          'This will permanently delete all logged sets for '
          '"${record.exerciseName}". The exercise itself is kept.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(databaseProvider)
        .setsDao
        .deleteSetsByExercise(record.exerciseId);
    ref.invalidate(personalRecordsProvider);
  }

  void _openHistory(BuildContext context, PersonalRecordEntry record) {
    Navigator.of(
      context,
    ).push(glassRoute(ExerciseHistoryScreen(record: record)));
  }

  @override
  Widget build(BuildContext context) {
    final prAsync = ref.watch(personalRecordsProvider);
    final goalsAsync = ref.watch(exerciseGoalsProvider);
    final milestonePrefsAsync = ref.watch(milestonePrefsProvider);
    final allExercisesAsync = ref.watch(exercisesProvider);
    final muscleMapAsync = ref.watch(exerciseMuscleMapProvider);
    final latestBw = ref.watch(latestBodyweightProvider).valueOrNull?.weightKg;
    final profileBw = ref.watch(userProfileProvider).valueOrNull?.weightKg;
    final bodyweightKg = latestBw ?? profileBw ?? 80.0;

    // Active (non-archived) exercises from exercisesProvider
    final allExercises = (allExercisesAsync.valueOrNull ?? const [])
        .where((e) => !e.archived)
        .toList();
    final exerciseById = {for (final e in allExercises) e.id: e};

    // Only keep records for non-archived exercises
    final rawRecords = prAsync.valueOrNull ?? const [];
    final records = rawRecords
        .where(
          (r) => exerciseById.isEmpty || exerciseById.containsKey(r.exerciseId),
        )
        .toList();
    final prMap = {for (final r in records) r.exerciseId: r};

    final goalsMap = goalsAsync.valueOrNull ?? const {};
    final milestonePrefs =
        milestonePrefsAsync.valueOrNull ?? const MilestonePrefs();
    final muscleMap = muscleMapAsync.valueOrNull ?? const {};

    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader(title: 'Progress'),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
              AppSpace.gutter,
              AppSpace.md,
            ),
            child: Segmented<int>(
              options: const [
                SegmentOption(0, 'Goals'),
                SegmentOption(1, 'BW ratio'),
                SegmentOption(2, 'All lifts'),
                SegmentOption(3, 'Log'),
              ],
              selected: _selectedSegment,
              onChanged: (i) => setState(() => _selectedSegment = i),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: switch (_selectedSegment) {
                0 => _buildGoalsTab(
                  context,
                  records: records,
                  prMap: prMap,
                  goalsMap: goalsMap,
                  allExercises: allExercises,
                  exerciseById: exerciseById,
                  muscleMap: muscleMap,
                ),
                1 => _buildMilestonesTab(
                  context,
                  records: records,
                  prMap: prMap,
                  allExercises: allExercises,
                  exerciseById: exerciseById,
                  goalsMap: goalsMap,
                  muscleMap: muscleMap,
                  milestonePrefs: milestonePrefs,
                  bodyweightKg: bodyweightKg,
                ),
                2 => _buildAllLiftsTab(
                  context,
                  records: records,
                  prMap: prMap,
                  goalsMap: goalsMap,
                  muscleMap: muscleMap,
                ),
                _ => const _EmbeddedSessionHistoryTab(),
              },
            ),
          ),
        ],
      ),
    );
  }

  /// List padding under the header: gutters, and room for the tab bar.
  EdgeInsets _listPadding(BuildContext context) => EdgeInsets.fromLTRB(
    AppSpace.gutter,
    0,
    AppSpace.gutter,
    MediaQuery.of(context).padding.bottom + 96,
  );

  // ── Segment 0: Pinned lift goals ────────────────────────────────────────────

  Widget _buildGoalsTab(
    BuildContext context, {
    required List<PersonalRecordEntry> records,
    required Map<int, PersonalRecordEntry> prMap,
    required Map<int, ExerciseLiftGoal> goalsMap,
    required List<Exercise> allExercises,
    required Map<int, Exercise> exerciseById,
    required Map<int, List<ExerciseMuscle>> muscleMap,
  }) {
    // Filter out goals belonging to archived/deleted exercises
    final goalEntries =
        goalsMap.values
            .where(
              (g) =>
                  exerciseById.isEmpty ||
                  exerciseById.containsKey(g.exerciseId),
            )
            .toList()
          ..sort((a, b) => a.exerciseId.compareTo(b.exerciseId));

    final suggestedLifts = records
        .where((r) => !r.isTimed && !goalsMap.containsKey(r.exerciseId))
        .take(5)
        .toList();

    void pickGoal() => _showPickExerciseSheet(
      context,
      title: 'Choose a lift',
      allExercises: allExercises,
      prMap: prMap,
      goalsMap: goalsMap,
      muscleMap: muscleMap,
      onChosen: (chosen) => _promptGoalForExercise(
        context,
        exerciseId: chosen.id,
        exerciseName: chosen.name,
        existingPr: prMap[chosen.id],
        existingGoal: goalsMap[chosen.id],
      ),
    );

    return ListView(
      padding: _listPadding(context),
      children: [
        GroupLabel(
          'Lift goals',
          trailing: TextAction(
            label: 'Add goal',
            icon: Icons.add_rounded,
            dense: true,
            onPressed: pickGoal,
          ),
        ),
        if (goalEntries.isEmpty) ...[
          AppCard(
            child: EmptyState(
              icon: Icons.flag_rounded,
              title: 'Set targets for your key lifts',
              message:
                  'Pin a main lift to track it toward a target weight '
                  'and reps.',
              action: suggestedLifts.isEmpty
                  ? SecondaryButton(
                      label: 'Choose exercise',
                      icon: Icons.add_rounded,
                      expand: false,
                      onPressed: pickGoal,
                    )
                  : null,
            ),
          ),
          if (suggestedLifts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            const GroupLabel('Quick set from your logged lifts'),
            AppCard.rows(
              children: [
                for (final pr in suggestedLifts)
                  ListRow(
                    title: pr.exerciseName,
                    subtitle: 'PR ${fmtKg(pr.maxWeightKg)} kg',
                    chevron: false,
                    trailing: Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: context.colors.accent,
                    ),
                    onTap: () => _promptGoalForExercise(
                      context,
                      exerciseId: pr.exerciseId,
                      exerciseName: pr.exerciseName,
                      existingPr: pr,
                    ),
                  ),
              ],
            ),
          ],
        ] else
          for (final goal in goalEntries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
              child: Builder(
                builder: (context) {
                  final ex = exerciseById[goal.exerciseId];
                  final pr = prMap[goal.exerciseId];
                  final name =
                      pr?.exerciseName ??
                      ex?.name ??
                      'Exercise #${goal.exerciseId}';
                  final category = pr?.exerciseCategory ?? ex?.category ?? '';
                  return LiftGoalCard(
                    exerciseName: name,
                    primaryMuscle: _primaryMuscleFor(
                      goal.exerciseId,
                      name,
                      category,
                      muscleMap,
                    ),
                    goal: goal,
                    pr: pr,
                    onEditGoal: () => _promptGoalForExercise(
                      context,
                      exerciseId: goal.exerciseId,
                      exerciseName: name,
                      existingPr: pr,
                      existingGoal: goal,
                    ),
                    onOpenHistory: () => _openHistory(
                      context,
                      pr ??
                          PersonalRecordEntry(
                            exerciseId: goal.exerciseId,
                            exerciseName: name,
                            exerciseCategory: category,
                            isTimed: false,
                            maxWeightKg: 0,
                            estimatedOneRm: 0,
                          ),
                    ),
                  );
                },
              ),
            ),
      ],
    );
  }

  // ── Segment 1: Bodyweight ratio milestones (reorderable, removable) ────────

  bool _isCompoundMilestoneLift(String name) {
    final n = name.toLowerCase();
    return n.contains('bench') ||
        n.contains('squat') ||
        n.contains('deadlift') ||
        n.contains('romanian') ||
        n.contains('rdl') ||
        n.contains('overhead press') ||
        n.contains('shoulder press') ||
        n.contains('barbell row') ||
        n.contains('pull-up') ||
        n.contains('lat pulldown');
  }

  Widget _buildMilestonesTab(
    BuildContext context, {
    required List<PersonalRecordEntry> records,
    required Map<int, PersonalRecordEntry> prMap,
    required List<Exercise> allExercises,
    required Map<int, Exercise> exerciseById,
    required Map<int, ExerciseLiftGoal> goalsMap,
    required Map<int, List<ExerciseMuscle>> muscleMap,
    required MilestonePrefs milestonePrefs,
    required double bodyweightKg,
  }) {
    // Candidate exercises: default compound lifts with logged sets + any explicitly included
    final defaultCandidates = records
        .where((r) => !r.isTimed && _isCompoundMilestoneLift(r.exerciseName))
        .toList();
    final baseList = defaultCandidates.isNotEmpty
        ? defaultCandidates
        : records.where((r) => !r.isTimed).take(5).toList();

    final byId = <int, PersonalRecordEntry>{
      for (final r in baseList)
        if (!milestonePrefs.hiddenIds.contains(r.exerciseId)) r.exerciseId: r,
    };

    // Add any explicitly included exercises
    for (final id in milestonePrefs.includedIds) {
      if (milestonePrefs.hiddenIds.contains(id)) continue;
      if (byId.containsKey(id)) continue;
      final pr = prMap[id];
      if (pr != null && !pr.isTimed) {
        byId[id] = pr;
      } else {
        final ex = exerciseById[id];
        if (ex != null && !ex.isTimedMode && !ex.archived) {
          byId[id] = PersonalRecordEntry(
            exerciseId: ex.id,
            exerciseName: ex.name,
            exerciseCategory: ex.category,
            isTimed: false,
            maxWeightKg: 0,
            estimatedOneRm: 0,
          );
        }
      }
    }

    // Apply user's custom order
    final ordered = <PersonalRecordEntry>[];
    for (final id in milestonePrefs.orderedIds) {
      final item = byId.remove(id);
      if (item != null) ordered.add(item);
    }
    ordered.addAll(byId.values);

    void addLift() => _showPickExerciseSheet(
      context,
      title: 'Add a lift',
      allExercises: allExercises,
      prMap: prMap,
      goalsMap: goalsMap,
      muscleMap: muscleMap,
      onChosen: (chosen) async {
        await addOrRestoreMilestoneLift(chosen.id);
        ref.invalidate(milestonePrefsProvider);
      },
    );

    final padding = _listPadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: padding.left),
          child: GroupLabel(
            'At ${fmtKg(bodyweightKg)} kg bodyweight',
            trailing: TextAction(
              label: 'Add lift',
              icon: Icons.add_rounded,
              dense: true,
              onPressed: addLift,
            ),
          ),
        ),
        Expanded(
          child: ordered.isEmpty
              ? ListView(
                  padding: padding,
                  children: [
                    AppCard(
                      child: EmptyState(
                        icon: Icons.fitness_center_rounded,
                        title: 'No lifts pinned',
                        message:
                            'Add a lift to compare its 1RM with your '
                            'bodyweight.',
                        action: SecondaryButton(
                          label: 'Add lift',
                          icon: Icons.add_rounded,
                          expand: false,
                          onPressed: addLift,
                        ),
                      ),
                    ),
                  ],
                )
              : ReorderableListView.builder(
                  padding: padding,
                  buildDefaultDragHandles: false,
                  // No lifted shadow while dragging (no shadows in the kit).
                  proxyDecorator: (child, _, _) =>
                      Material(type: MaterialType.transparency, child: child),
                  onReorder: (oldIndex, newIndex) async {
                    if (newIndex > oldIndex) newIndex--;
                    final list = List<PersonalRecordEntry>.from(ordered);
                    final moved = list.removeAt(oldIndex);
                    list.insert(newIndex, moved);
                    await saveMilestoneOrder(
                      list.map((e) => e.exerciseId).toList(),
                    );
                    ref.invalidate(milestonePrefsProvider);
                  },
                  itemCount: ordered.length,
                  itemBuilder: (ctx, index) {
                    final pr = ordered[index];
                    return MilestoneCard(
                      key: ValueKey('milestone_${pr.exerciseId}'),
                      index: index,
                      pr: pr,
                      bodyweightKg: bodyweightKg,
                      onRemove: () async {
                        await removeMilestoneLift(pr.exerciseId);
                        ref.invalidate(milestonePrefsProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Removed ${pr.exerciseName} from BW ratio',
                              ),
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () async {
                                  await addOrRestoreMilestoneLift(
                                    pr.exerciseId,
                                  );
                                  ref.invalidate(milestonePrefsProvider);
                                },
                              ),
                            ),
                          );
                        }
                      },
                      onTap: () => _openHistory(context, pr),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ── Segment 2: All lifts, filtered by muscle region ────────────────────────

  Widget _buildAllLiftsTab(
    BuildContext context, {
    required List<PersonalRecordEntry> records,
    required Map<int, PersonalRecordEntry> prMap,
    required Map<int, ExerciseLiftGoal> goalsMap,
    required Map<int, List<ExerciseMuscle>> muscleMap,
  }) {
    // Filter by muscle region first
    var filtered = records.where((r) {
      if (_selectedRegion == 'All') return true;
      final region = _regionFor(
        r.exerciseId,
        r.exerciseName,
        r.exerciseCategory,
        muscleMap,
      );
      return region == _selectedRegion;
    }).toList();

    // Apply smart search ranking when searching
    if (_searchQuery.trim().isNotEmpty) {
      final dummyExercises = [
        for (final r in filtered)
          Exercise(
            id: r.exerciseId,
            name: r.exerciseName,
            category: r.exerciseCategory,
            isTimed: r.isTimed,
            trackingMode: r.trackingMode.dbValue,
            archived: false,
            deprecated: false,
            muscleNeedsReview: false,
            syncId: '',
            updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          ),
      ];
      final ranked = _smartFilterAndRankExercises(
        exercises: dummyExercises,
        query: _searchQuery,
        prMap: prMap,
        muscleMap: muscleMap,
      );
      final recById = {for (final r in filtered) r.exerciseId: r};
      filtered = [
        for (final ex in ranked)
          if (recById[ex.id] != null) recById[ex.id]!,
      ];
    }

    const regionOrder = [
      'Chest',
      'Back',
      'Legs',
      'Shoulders',
      'Arms',
      'Core',
      'Neck',
      'Other',
      'Conditioning',
    ];

    final primaryByExerciseId = <int, String>{
      for (final r in filtered)
        r.exerciseId: _primaryMuscleFor(
          r.exerciseId,
          r.exerciseName,
          r.exerciseCategory,
          muscleMap,
        ),
    };

    final byRegion = <String, List<PersonalRecordEntry>>{};
    for (final r in filtered) {
      final reg = _regionFor(
        r.exerciseId,
        r.exerciseName,
        r.exerciseCategory,
        muscleMap,
      );
      (byRegion[reg] ??= []).add(r);
    }

    // Sort lifts inside each region by primary muscle group first (so Lats,
    // Upper Back, Traps, etc. stay grouped cleanly instead of interleaving),
    // then alphabetically by exercise name.
    for (final list in byRegion.values) {
      list.sort((a, b) {
        final ma = primaryByExerciseId[a.exerciseId] ?? '';
        final mb = primaryByExerciseId[b.exerciseId] ?? '';
        final ia = kTrainableMuscles.indexOf(ma);
        final ib = kTrainableMuscles.indexOf(mb);
        final orderA = ia == -1 ? 999 : ia;
        final orderB = ib == -1 ? 999 : ib;
        final cmp = orderA.compareTo(orderB);
        if (cmp != 0) return cmp;
        return a.exerciseName.toLowerCase().compareTo(
          b.exerciseName.toLowerCase(),
        );
      });
    }

    final orderedRegions = byRegion.keys.toList()
      ..sort((a, b) {
        final ia = regionOrder.indexOf(a);
        final ib = regionOrder.indexOf(b);
        return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
      });

    Widget row(PersonalRecordEntry record) => LiftRecordRow(
      record: record,
      primaryMuscle: primaryByExerciseId[record.exerciseId] ?? 'Other',
      goal: goalsMap[record.exerciseId],
      trend: record.isWeightedReps
          ? [
              for (final p
                  in ref
                          .watch(strengthHistoryProvider(record.exerciseId))
                          .valueOrNull ??
                      const <WeightHistoryPoint>[])
                p.maxWeightKg,
            ]
          : const [],
      onTap: () => _openHistory(context, record),
      onLongPress: () => _confirmDeleteRecord(record),
      onSetGoal: () => _promptGoalForExercise(
        context,
        exerciseId: record.exerciseId,
        exerciseName: record.exerciseName,
        existingPr: record,
        existingGoal: goalsMap[record.exerciseId],
      ),
    );

    final padding = _listPadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: padding.left),
          child: TextField(
            style: context.type.body,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: const InputDecoration(
              hintText: 'Search logged lifts',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            itemCount: _regions.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpace.sm),
            itemBuilder: (_, i) => Choice(
              label: _regions[i],
              selected: _selectedRegion == _regions[i],
              onSelected: (_) => setState(() => _selectedRegion = _regions[i]),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: filtered.isEmpty
              ? ListView(
                  padding: padding,
                  children: [
                    records.isEmpty
                        ? const EmptyState(
                            icon: Icons.fitness_center_rounded,
                            title: 'No logged lifts yet',
                            message:
                                'Finish a workout to see your records here.',
                          )
                        : const EmptyState(
                            icon: Icons.search_rounded,
                            title: 'No matching lifts',
                            message: 'Try another name or muscle group.',
                          ),
                  ],
                )
              : ListView(
                  padding: padding,
                  children: [
                    if (_searchQuery.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      AppCard.rows(
                        children: [for (final r in filtered) row(r)],
                      ),
                    ] else
                      for (final region in orderedRegions) ...[
                        GroupLabel(
                          region,
                          trailing: Text(
                            '${byRegion[region]!.length}',
                            style: context.type.meta,
                          ),
                        ),
                        AppCard.rows(
                          children: [for (final r in byRegion[region]!) row(r)],
                        ),
                        const SizedBox(height: AppSpace.md),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}

// ─── Segment 3: Session log ──────────────────────────────────────────────────

class _EmbeddedSessionHistoryTab extends ConsumerWidget {
  const _EmbeddedSessionHistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionHistoryProvider);
    final statsAsync = ref.watch(allSessionStatsProvider);
    final t = context.type;

    return sessionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e', style: t.meta)),
      data: (entries) {
        if (entries.isEmpty) {
          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            children: const [
              EmptyState(
                icon: Icons.history_rounded,
                title: 'No workout sessions logged yet',
                message: 'Finished workouts show up here.',
              ),
            ],
          );
        }

        final stats = statsAsync.asData?.value ?? {};
        final now = DateTime.now();
        final weekAgo = now.subtract(const Duration(days: 7));
        final sessionsThisWeek = entries
            .where((e) => !e.session.date.isBefore(weekAgo))
            .length;
        final totalPrs = stats.values.fold<int>(0, (sum, s) => sum + s.prCount);

        // Group by month, newest first (entries already come newest first).
        final months = <({DateTime month, List<SessionWithProgram> items})>[];
        for (final e in entries) {
          final d = e.session.date;
          if (months.isEmpty ||
              months.last.month.year != d.year ||
              months.last.month.month != d.month) {
            months.add((month: DateTime(d.year, d.month), items: []));
          }
          months.last.items.add(e);
        }

        return ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.gutter,
            0,
            AppSpace.gutter,
            MediaQuery.of(context).padding.bottom + 96,
          ),
          children: [
            SessionLogSummary(
              totalSessions: entries.length,
              lastSevenDays: sessionsThisWeek,
              totalPrs: totalPrs,
            ),
            for (final m in months) ...[
              const SizedBox(height: AppSpace.md),
              GroupLabel(fmtMonth(m.month)),
              AppCard.rows(
                children: [
                  for (final entry in m.items)
                    SessionLogRow(
                      entry: entry,
                      stats: stats[entry.session.id],
                      onTap: () => Navigator.of(context).push(
                        glassRoute(SessionDetailScreen(session: entry.session)),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
