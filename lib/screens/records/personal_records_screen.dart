import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../models/fasting.dart';
import '../../models/personal_record_entry.dart';
import '../../models/weekly_pr_entry.dart';
import '../../models/weight_history_point.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/fasting_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../providers/session_providers.dart';
import '../../providers/shell_providers.dart';
import '../../providers/user_profile_provider.dart';
import '../../services/feature_flags.dart';
import '../../utils/constants.dart';
import '../../utils/fasting_calculations.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../fasting/fasting_screen.dart';
import '../fasting/widgets/fasting_setup_sheet.dart';
import '../home/widgets/fasting_card.dart';
import 'exercise_history_screen.dart';
import 'widgets/lift_goal_card.dart';
import 'widgets/lift_goal_sheet.dart';
import 'widgets/lift_picker_sheet.dart';
import 'widgets/lift_record_row.dart';
import 'widgets/milestone_card.dart';
import 'widgets/records_format.dart';
import 'widgets/weekly_pr_list.dart';

class PersonalRecordsScreen extends ConsumerStatefulWidget {
  const PersonalRecordsScreen({super.key});

  @override
  ConsumerState<PersonalRecordsScreen> createState() =>
      _PersonalRecordsScreenState();
}

class _PersonalRecordsScreenState extends ConsumerState<PersonalRecordsScreen>
    with SingleTickerProviderStateMixin {
  /// The page shown; Today asks for one through [progressPageRequestProvider].
  late final TabController _pages = TabController(
    length: 3,
    vsync: this,
    initialIndex: ref.read(progressPageRequestProvider).page,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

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
  }

  void _openHistory(BuildContext context, PersonalRecordEntry record) {
    Navigator.of(
      context,
    ).push(glassRoute(ExerciseHistoryScreen(record: record)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(progressPageRequestProvider, (previous, next) {
      if (previous?.serial != next.serial) _pages.animateTo(next.page);
    });
    final weeklyPrs = ref.watch(weeklyPRsProvider).valueOrNull ?? const [];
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
      // Three pages under one title, switched by Instagram-style icon tabs
      // or by swiping. The session log lives in Hub → History.
      body: LargeTitleTabView(
        controller: _pages,
        title: 'Progress',
        tabs: const [
          AppTabItem(
            'Goals',
            icon: Icons.flag_outlined,
            selectedIcon: Icons.flag_rounded,
          ),
          AppTabItem(
            'BW ratio',
            icon: Icons.balance_outlined,
            selectedIcon: Icons.balance_rounded,
          ),
          AppTabItem(
            'All lifts',
            icon: Icons.view_list_outlined,
            selectedIcon: Icons.view_list_rounded,
          ),
        ],
        pages: [
          [
            _buildGoalsTab(
              context,
              weeklyPrs: weeklyPrs,
              records: records,
              prMap: prMap,
              goalsMap: goalsMap,
              allExercises: allExercises,
              exerciseById: exerciseById,
              muscleMap: muscleMap,
            ),
          ],
          [
            _buildMilestonesTab(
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
          ],
          [
            _buildAllLiftsTab(
              context,
              records: records,
              prMap: prMap,
              goalsMap: goalsMap,
              muscleMap: muscleMap,
            ),
          ],
        ],
      ),
    );
  }

  /// The screen gutters around a tab's content.
  static const _gutters = EdgeInsets.symmetric(horizontal: AppSpace.gutter);

  // ── Segment 0: Pinned lift goals ────────────────────────────────────────────

  Widget _buildGoalsTab(
    BuildContext context, {
    required List<WeeklyPREntry> weeklyPrs,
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

    return SliverPadding(
      padding: _gutters,
      sliver: SliverList.list(
        children: [
          // This week's PRs lead the page; Today links here.
          if (weeklyPrs.isNotEmpty) ...[
            const GroupLabel('Personal records this week'),
            AppCard(child: WeeklyPRList(prs: weeklyPrs, showHeader: false)),
            const SizedBox(height: AppSpace.lg),
          ],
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
          // Fasting (spec §6.4), behind the flag.
          if (ref.watch(featureEnabledProvider(AppFeature.fasting))) ...[
            const SizedBox(height: AppSpace.lg),
            const GoalsFastingSection(),
          ],
        ],
      ),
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

    return SliverPadding(
      padding: _gutters,
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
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
          ordered.isEmpty
              ? SliverToBoxAdapter(
                  child: AppCard(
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
                )
              : SliverReorderableList(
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
        ],
      ),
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

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: _gutters,
          sliver: SliverToBoxAdapter(
            child: TextField(
              style: context.type.body,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: const InputDecoration(
                hintText: 'Search logged lifts',
                prefixIcon: Icon(Icons.search_rounded, size: 20),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: _gutters,
                itemCount: _regions.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpace.sm),
                itemBuilder: (_, i) => Choice(
                  label: _regions[i],
                  selected: _selectedRegion == _regions[i],
                  onSelected: (_) =>
                      setState(() => _selectedRegion = _regions[i]),
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: _gutters,
          sliver: SliverList.list(
            children: [
              if (filtered.isEmpty)
                records.isEmpty
                    ? const EmptyState(
                        icon: Icons.fitness_center_rounded,
                        title: 'No logged lifts yet',
                        message: 'Finish a workout to see your records here.',
                      )
                    : const EmptyState(
                        icon: Icons.search_rounded,
                        title: 'No matching lifts',
                        message: 'Try another name or muscle group.',
                      )
              else if (_searchQuery.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpace.lg),
                AppCard.rows(children: [for (final r in filtered) row(r)]),
              ] else
                for (var i = 0; i < orderedRegions.length; i++) ...[
                  // Hue's spacing: a clear gap above each group.
                  SizedBox(height: i == 0 ? AppSpace.md : AppSpace.section),
                  GroupLabel(
                    orderedRegions[i],
                    trailing: Text(
                      '${byRegion[orderedRegions[i]]!.length}',
                      style: context.type.meta,
                    ),
                  ),
                  AppCard.rows(
                    children: [
                      for (final r in byRegion[orderedRegions[i]]!) row(r),
                    ],
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Progress → Goals: the "Fasting" section (fasting spec §6.4). One card
/// with the streak and the last seven days that opens the Fasting screen,
/// or before any schedule exists the empty state with "Set up fasting".
/// The caller checks the feature flag.
class GoalsFastingSection extends ConsumerWidget {
  const GoalsFastingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheduleRows = ref.watch(fastingScheduleProvider);
    if (!scheduleRows.hasValue) return const SizedBox.shrink();
    final schedule = ref.watch(fastingScheduleModelProvider);

    if (schedule == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupLabel('Fasting'),
          AppCard(
            child: EmptyState(
              icon: Icons.timer_outlined,
              title: 'Track your fasts',
              message:
                  'Timed fasts and fast days feed your calorie targets and '
                  'weigh-in trend.',
              action: SecondaryButton(
                label: 'Set up fasting',
                expand: false,
                onPressed: () => showFastingSetupSheet(context),
              ),
            ),
          ),
        ],
      );
    }

    final t = context.type;
    final c = context.colors;
    final spans = ref.watch(fastSpansProvider).valueOrNull ?? const [];
    final logs = ref.watch(fastDayLogsProvider).valueOrNull ?? const [];
    final now = ref.watch(fastingClockProvider).valueOrNull ?? DateTime.now();
    final streak = FastingCalculations.streak(spans, logs, schedule, now);
    final lastSeven = _lastSevenDays(spans, logs, schedule, now);
    final done = lastSeven.where((d) => d).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('Fasting'),
        AppCard(
          onTap: () =>
              Navigator.of(context).push(glassRoute(const FastingScreen())),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      FastingCard.streakLabel(streak) ?? 'No streak yet',
                      style: t.statSmall,
                    ),
                    const SizedBox(height: 2),
                    Text('$done of the last 7 days', style: t.meta),
                    const SizedBox(height: AppSpace.md),
                    DayDots(days: lastSeven, today: now),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.textFaint),
            ],
          ),
        ),
      ],
    );
  }

  /// The last seven days, today last: a fast reached its target (on the
  /// day it ended) or a fast day was done.
  static List<bool> _lastSevenDays(
    List<FastSpan> spans,
    List<FastDayLog> logs,
    FastingSchedule schedule,
    DateTime now,
  ) {
    final from = fastingAddDays(fastingDateOnly(now), -6);
    final weekStart = fastingWeekStartOf(from);
    final success = <DateTime, bool>{
      for (final start in [weekStart, fastingAddDays(weekStart, 7)])
        for (final m in FastingCalculations.weekMarks(
          start,
          spans,
          logs,
          schedule,
          now,
        ))
          m.day: m.success,
    };
    return [
      for (var i = 0; i < 7; i++) success[fastingAddDays(from, i)] ?? false,
    ];
  }
}
