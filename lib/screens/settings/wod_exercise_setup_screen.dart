import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import '../../database/app_database.dart';
import '../../models/exercise_muscle_seed.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../utils/constants.dart';
import '../../utils/exercise_deduplicator.dart';
import '../../utils/rir_conversion.dart';
import '../../widgets/ui/ui.dart';
import 'widgets/muscle_assignment_sheet.dart';
import 'widgets/program_widgets.dart';
import 'widgets/wod_exercise_cards.dart';

// ── Local list model ───────────────────────────────────────────────────────────

/// A WOD-level item — either a standalone exercise or a circuit.
sealed class _Item {
  int get wodSortOrder;
}

class _StandaloneItem extends _Item {
  final WodTemplateExercise exercise;
  @override
  int get wodSortOrder => exercise.sortOrder;
  _StandaloneItem(this.exercise);
}

class _CircuitItem extends _Item {
  WodExerciseGroup group;
  List<WodTemplateExercise> exercises;
  @override
  int get wodSortOrder => group.sortOrder;
  _CircuitItem({required this.group, required this.exercises});
}

// ── Screen ─────────────────────────────────────────────────────────────────────

class WodExerciseSetupScreen extends ConsumerStatefulWidget {
  final int wodTemplateId;
  const WodExerciseSetupScreen({super.key, required this.wodTemplateId});

  @override
  ConsumerState<WodExerciseSetupScreen> createState() =>
      _WodExerciseSetupScreenState();
}

class _WodExerciseSetupScreenState
    extends ConsumerState<WodExerciseSetupScreen> {
  List<_Item> _items = [];
  String _wodName = 'Exercises';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final standaloneExercises = await db.programsDao.getTemplateExercises(
      widget.wodTemplateId,
    );
    final groups = await db.programsDao.getGroupsForWod(widget.wodTemplateId);
    final wodResult = await (db.select(
      db.wodTemplates,
    )..where((w) => w.id.equals(widget.wodTemplateId))).getSingleOrNull();

    final items = <_Item>[
      for (final e in standaloneExercises) _StandaloneItem(e),
    ];
    for (final g in groups) {
      final exs = await db.programsDao.getExercisesForGroup(g.id);
      items.add(_CircuitItem(group: g, exercises: exs));
    }
    items.sort((a, b) => a.wodSortOrder.compareTo(b.wodSortOrder));

    if (!mounted) return;
    setState(() {
      _items = items;
      _wodName = wodResult?.name ?? 'Exercises';
      _loading = false;
    });
  }

  int get _nextSortOrder => _items.isEmpty
      ? 1
      : _items.map((e) => e.wodSortOrder).reduce((a, b) => a > b ? a : b) + 1;

  // ── Add standalone exercise ─────────────────────────────────────────────────

  Future<void> _addExercise({int? groupId}) async {
    final allExercises = await ref
        .read(databaseProvider)
        .exercisesDao
        .getAllExercises();
    if (!mounted) return;

    final picked = await showAppSheet<Exercise>(
      context,
      builder: (ctx) => _ExercisePickerSheet(
        title: groupId != null ? 'Add to circuit' : 'Add exercise',
        exercises: allExercises,
        onCreateNew: (name, muscles, mode) =>
            _createAndPickExercise(name, muscles, mode),
      ),
    );
    if (picked == null) return;

    final db = ref.read(databaseProvider);
    if (groupId != null) {
      // Add to circuit — sortOrder = position within circuit
      final circuitItem = _items.whereType<_CircuitItem>().firstWhere(
        (c) => c.group.id == groupId,
      );
      final nextInGroup = circuitItem.exercises.isEmpty
          ? 1
          : circuitItem.exercises
                    .map((e) => e.sortOrder)
                    .reduce((a, b) => a > b ? a : b) +
                1;
      await db.programsDao.insertWodTemplateExercise(
        WodTemplateExercisesCompanion(
          wodTemplateId: Value(widget.wodTemplateId),
          exerciseId: Value(picked.id),
          groupId: Value(groupId),
          sortOrder: Value(nextInGroup),
          targetSets: const Value(1), // circuits: 1 rep per exercise per round
          repRangeMin: picked.isTimedMode ? const Value(30) : const Value(10),
          repRangeMax: picked.isTimedMode ? const Value(30) : const Value(12),
        ),
      );
    } else {
      // Standalone
      await db.programsDao.insertWodTemplateExercise(
        WodTemplateExercisesCompanion(
          wodTemplateId: Value(widget.wodTemplateId),
          exerciseId: Value(picked.id),
          sortOrder: Value(_nextSortOrder),
          targetSets: const Value(3),
          repRangeMin: picked.isTimedMode ? const Value(30) : const Value(10),
          repRangeMax: picked.isTimedMode ? const Value(60) : const Value(12),
        ),
      );
    }
    _load();
  }

  Future<Exercise?> _createAndPickExercise(
    String name,
    List<ExerciseMuscleSeed> muscles,
    ExerciseTrackingMode mode,
  ) async {
    final db = ref.read(databaseProvider);
    final primary = muscles
        .where((m) => m.role == ExerciseMuscleRole.primary)
        .map((m) => m.muscle)
        .firstOrNull;
    final category =
        (primary != null ? regionForMuscle(primary) : null) ??
        primary ??
        'Other';
    final id = await db.exercisesDao.insertExercise(
      ExercisesCompanion(
        name: Value(name),
        category: Value(category),
        isTimed: Value(mode == ExerciseTrackingMode.timed),
        trackingMode: Value(mode.dbValue),
      ),
    );
    await db.exercisesDao.setMusclesForExercise(id, muscles);
    ref.invalidate(exercisesProvider);
    ref.invalidate(exerciseMuscleMapProvider);
    final allExercises = await db.exercisesDao.getAllExercises();
    return allExercises.where((e) => e.id == id).firstOrNull;
  }

  // ── Add circuit ─────────────────────────────────────────────────────────────

  Future<void> _addCircuit() async {
    final config = await _showCircuitDialog();
    if (config == null) return;
    final db = ref.read(databaseProvider);
    await db.programsDao.insertGroup(
      WodExerciseGroupsCompanion(
        wodTemplateId: Value(widget.wodTemplateId),
        sortOrder: Value(_nextSortOrder),
        name: Value(config.name.isEmpty ? null : config.name),
        rounds: Value(config.rounds),
        restBetweenExercisesSeconds: Value(config.restBetweenExercises),
        restBetweenRoundsSeconds: Value(config.restBetweenRounds),
      ),
    );
    await _load();
    // Auto-open exercise picker for the newly created circuit
    if (mounted) {
      final newCircuit = _items.whereType<_CircuitItem>().lastOrNull;
      if (newCircuit != null) {
        await _addExercise(groupId: newCircuit.group.id);
      }
    }
  }

  Future<void> _editCircuit(_CircuitItem item) async {
    final config = await _showCircuitDialog(existing: item.group);
    if (config == null) return;
    final db = ref.read(databaseProvider);
    await db.programsDao.updateGroup(
      WodExerciseGroupsCompanion(
        id: Value(item.group.id),
        wodTemplateId: Value(item.group.wodTemplateId),
        sortOrder: Value(item.group.sortOrder),
        name: Value(config.name.isEmpty ? null : config.name),
        rounds: Value(config.rounds),
        restBetweenExercisesSeconds: Value(config.restBetweenExercises),
        restBetweenRoundsSeconds: Value(config.restBetweenRounds),
      ),
    );
    _load();
  }

  Future<void> _deleteCircuit(_CircuitItem item) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete circuit?',
      message:
          'All exercises in this circuit will also be removed from the WOD.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    // Delete exercises in circuit, then the group
    for (final e in item.exercises) {
      await ref
          .read(databaseProvider)
          .programsDao
          .deleteWodTemplateExercise(e.id);
    }
    await ref.read(databaseProvider).programsDao.deleteGroup(item.group.id);
    _load();
  }

  // ── Edit standalone exercise ────────────────────────────────────────────────

  Future<void> _editEntry(
    WodTemplateExercise entry,
    Exercise exercise, {
    bool inCircuit = false,
  }) async {
    final result = await showAppSheet<_ExerciseConfig>(
      context,
      builder: (ctx) => _EditExerciseSheet(
        entry: entry,
        exercise: exercise,
        inCircuit: inCircuit,
      ),
    );
    if (result == null) return;

    if (result.isTimed != exercise.isTimed) {
      await ref
          .read(databaseProvider)
          .exercisesDao
          .updateExercise(
            ExercisesCompanion(
              id: Value(exercise.id),
              name: Value(exercise.name),
              category: Value(exercise.category),
              isTimed: Value(result.isTimed),
            ),
          );
      ref.invalidate(exercisesProvider);
    }

    await ref
        .read(databaseProvider)
        .programsDao
        .updateWodTemplateExercise(
          WodTemplateExercisesCompanion(
            id: Value(entry.id),
            wodTemplateId: Value(entry.wodTemplateId),
            exerciseId: Value(entry.exerciseId),
            groupId: Value(entry.groupId),
            sortOrder: Value(entry.sortOrder),
            targetSets: Value(result.sets),
            repRangeMin: Value(result.repMin),
            repRangeMax: Value(result.repMax),
            notes: Value(result.notes.isEmpty ? null : result.notes),
            restSeconds: Value(result.restAfterExerciseSeconds),
            restBetweenSetsSeconds: Value(result.restBetweenSetsSeconds),
            targetRpe: Value(
              result.targetRir != null ? rpeFromRir(result.targetRir!) : null,
            ),
            targetRir: Value(result.targetRir),
            videoUrl: Value(result.videoUrl),
          ),
        );
    _load();
  }

  Future<void> _deleteEntry(WodTemplateExercise entry) async {
    await ref
        .read(databaseProvider)
        .programsDao
        .deleteWodTemplateExercise(entry.id);
    _load();
  }

  // ── Circuit config dialog ───────────────────────────────────────────────────

  Future<_CircuitConfig?> _showCircuitDialog({
    WodExerciseGroup? existing,
  }) async {
    return showAppSheet<_CircuitConfig>(
      context,
      builder: (ctx) => _CircuitConfigSheet(existing: existing),
    );
  }

  // ── FAB action menu ─────────────────────────────────────────────────────────

  void _showAddMenu() {
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Add to workout',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListRow(
              icon: Icons.fitness_center_rounded,
              title: 'Exercise',
              subtitle: 'Standalone exercise with sets and reps',
              onTap: () {
                Navigator.pop(ctx);
                _addExercise();
              },
            ),
            ListRow(
              icon: Icons.loop_rounded,
              title: 'Circuit',
              subtitle: 'Exercises done as rounds (superset, circuit…)',
              onTap: () {
                Navigator.pop(ctx);
                _addCircuit();
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Reorder ─────────────────────────────────────────────────────────────────

  Future<void> _onReorderItems(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final item = _items.removeAt(oldIndex);
    _items.insert(newIndex, item);
    setState(() {});
    final db = ref.read(databaseProvider);
    for (int i = 0; i < _items.length; i++) {
      final it = _items[i];
      if (it is _StandaloneItem) {
        await db.programsDao.updateWodTemplateExercise(
          WodTemplateExercisesCompanion(
            id: Value(it.exercise.id),
            wodTemplateId: Value(it.exercise.wodTemplateId),
            exerciseId: Value(it.exercise.exerciseId),
            groupId: const Value(null),
            sortOrder: Value(i + 1),
            targetSets: Value(it.exercise.targetSets),
            repRangeMin: Value(it.exercise.repRangeMin),
            repRangeMax: Value(it.exercise.repRangeMax),
            notes: Value(it.exercise.notes),
            restSeconds: Value(it.exercise.restSeconds),
          ),
        );
      } else if (it is _CircuitItem) {
        await db.programsDao.updateGroup(
          WodExerciseGroupsCompanion(
            id: Value(it.group.id),
            wodTemplateId: Value(it.group.wodTemplateId),
            sortOrder: Value(i + 1),
            name: Value(it.group.name),
            rounds: Value(it.group.rounds),
            restBetweenExercisesSeconds: Value(
              it.group.restBetweenExercisesSeconds,
            ),
            restBetweenRoundsSeconds: Value(it.group.restBetweenRoundsSeconds),
          ),
        );
      }
    }
    // Reload to reflect persisted positions
    _load();
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final exercisesAsync = ref.watch(exercisesProvider);

    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = exercisesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            Center(child: Text('Error: $e', style: context.type.meta)),
        data: (allExercises) {
          final exerciseMap = {for (final e in allExercises) e.id: e};
          if (_items.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.fitness_center_rounded,
                title: 'No exercises yet',
                message: 'Add an exercise or a circuit',
              ),
            );
          }

          return ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.xs,
              AppSpace.gutter,
              AppSpace.xl,
            ),
            itemCount: _items.length,
            onReorder: _onReorderItems,
            proxyDecorator: (child, _, _) =>
                Material(type: MaterialType.transparency, child: child),
            itemBuilder: (context, i) {
              final item = _items[i];
              if (item is _StandaloneItem) {
                final exercise = exerciseMap[item.exercise.exerciseId];
                if (exercise == null) {
                  return const SizedBox.shrink(key: ValueKey('missing'));
                }
                return Padding(
                  key: ValueKey('s-${item.exercise.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                  child: WodExerciseCard(
                    templateExercise: item.exercise,
                    exercise: exercise,
                    dragIndex: i,
                    onEdit: () => _editEntry(item.exercise, exercise),
                    onRemove: () => _deleteEntry(item.exercise),
                  ),
                );
              } else if (item is _CircuitItem) {
                return Padding(
                  key: ValueKey('c-${item.group.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                  child: WodCircuitCard(
                    group: item.group,
                    exercises: item.exercises,
                    exerciseMap: exerciseMap,
                    dragIndex: i,
                    onEditCircuit: () => _editCircuit(item),
                    onDeleteCircuit: () => _deleteCircuit(item),
                    onAddExercise: () => _addExercise(groupId: item.group.id),
                    onEditExercise: (te, ex) =>
                        _editEntry(te, ex, inCircuit: true),
                    onRemoveExercise: _deleteEntry,
                  ),
                );
              }
              return const SizedBox.shrink(key: ValueKey('?'));
            },
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(title: _wodName),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: body,
            ),
          ),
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
                  label: 'Add to workout',
                  icon: Icons.add_rounded,
                  onPressed: _showAddMenu,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Circuit config dialog ──────────────────────────────────────────────────────

class _CircuitConfig {
  final String name;
  final int rounds;
  final int restBetweenExercises;
  final int restBetweenRounds;
  const _CircuitConfig({
    required this.name,
    required this.rounds,
    required this.restBetweenExercises,
    required this.restBetweenRounds,
  });
}

/// Name, rounds and the two rests of a circuit, in a sheet.
class _CircuitConfigSheet extends StatefulWidget {
  final WodExerciseGroup? existing;
  const _CircuitConfigSheet({this.existing});

  @override
  State<_CircuitConfigSheet> createState() => _CircuitConfigSheetState();
}

class _CircuitConfigSheetState extends State<_CircuitConfigSheet> {
  late int _rounds;
  late int _restBetweenEx;
  late int _restBetweenRounds;
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _rounds = widget.existing?.rounds ?? 3;
    _restBetweenEx = widget.existing?.restBetweenExercisesSeconds ?? 0;
    _restBetweenRounds = widget.existing?.restBetweenRoundsSeconds ?? 90;
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Circuit settings',
      primary: PrimaryButton(
        label: 'Save',
        onPressed: () => Navigator.pop(
          context,
          _CircuitConfig(
            name: _nameCtrl.text.trim(),
            rounds: _rounds,
            restBetweenExercises: _restBetweenEx,
            restBetweenRounds: _restBetweenRounds,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          LabeledField(
            label: 'Name',
            hint: 'optional',
            child: TextField(
              controller: _nameCtrl,
              autofocus: widget.existing == null,
              textCapitalization: TextCapitalization.sentences,
              style: context.type.body,
              decoration: const InputDecoration(
                hintText: 'e.g. Warm-up circuit, Finisher…',
              ),
            ),
          ),
          LabeledField(
            label: 'Rounds',
            child: ValueField(
              value: '$_rounds',
              unit: _rounds == 1 ? 'round' : 'rounds',
              semanticLabel: 'Rounds',
              onDecrement: _rounds > 1 ? () => setState(() => _rounds--) : null,
              onIncrement: _rounds < 20
                  ? () => setState(() => _rounds++)
                  : null,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Rest between exercises',
                  child: _RestField(
                    value: _restBetweenEx,
                    allowZero: true,
                    semanticLabel: 'Rest between exercises',
                    onChanged: (v) => setState(() => _restBetweenEx = v),
                  ),
                ),
              ),
              Expanded(
                child: LabeledField(
                  label: 'Rest between rounds',
                  child: _RestField(
                    value: _restBetweenRounds,
                    semanticLabel: 'Rest between rounds',
                    onChanged: (v) => setState(() => _restBetweenRounds = v),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Rest field ─────────────────────────────────────────────────────────────────

/// A rest in seconds as a [ValueField] with 15 s steppers, from 15 s (or
/// "None" when [allowZero]) to 10 min.
class _RestField extends StatelessWidget {
  final int value;
  final bool allowZero;
  final String semanticLabel;
  final ValueChanged<int> onChanged;

  const _RestField({
    required this.value,
    required this.semanticLabel,
    required this.onChanged,
    this.allowZero = false,
  });

  @override
  Widget build(BuildContext context) {
    final min = allowZero ? 0 : 15;
    return ValueField(
      value: value == 0 ? 'None' : formatSeconds(value),
      semanticLabel: semanticLabel,
      onDecrement: value > min
          ? () => onChanged((value - 15).clamp(min, 600))
          : null,
      onIncrement: value < 600
          ? () => onChanged((value + 15).clamp(min, 600))
          : null,
    );
  }
}

// ── Exercise picker sheet ──────────────────────────────────────────────────────

class _ExercisePickerSheet extends StatefulWidget {
  final String title;
  final List<Exercise> exercises;
  final Future<Exercise?> Function(
    String name,
    List<ExerciseMuscleSeed> muscles,
    ExerciseTrackingMode mode,
  )
  onCreateNew;

  const _ExercisePickerSheet({
    required this.title,
    required this.exercises,
    required this.onCreateNew,
  });

  @override
  State<_ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<_ExercisePickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.exercises
        .where((e) => matchesExerciseSearch(e.name, _query))
        .toList();

    final showCreateOption =
        _query.trim().isNotEmpty &&
        !filtered.any(
          (e) => e.name.toLowerCase() == _query.trim().toLowerCase(),
        );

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
              hintText: 'Search or type a new exercise name',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: filtered.isEmpty && !showCreateOption
                ? Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: Text(
                        'No exercises found',
                        style: context.type.meta,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    itemCount: filtered.length + (showCreateOption ? 1 : 0),
                    itemBuilder: (ctx, i) {
                      if (showCreateOption && i == 0) {
                        return ListRow(
                          icon: Icons.add_rounded,
                          iconActive: true,
                          title: 'Create "${_query.trim()}"',
                          subtitle: 'Add as a new exercise',
                          chevron: false,
                          onTap: () => _promptCreateNew(context),
                        );
                      }
                      final e = filtered[i - (showCreateOption ? 1 : 0)];
                      return ListRow(
                        title: e.name,
                        subtitle: e.category,
                        chevron: false,
                        onTap: () => Navigator.pop(context, e),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _promptCreateNew(BuildContext sheetCtx) async {
    List<ExerciseMuscleSeed> assignments = [];
    ExerciseTrackingMode trackingMode = ExerciseTrackingMode.weightedReps;
    final name = _query.trim();

    final confirmed = await showAppSheet<bool>(
      sheetCtx,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final t = ctx.type;
          final primarySeed = assignments
              .where((a) => a.role == ExerciseMuscleRole.primary)
              .firstOrNull;
          final secondarySeeds = assignments
              .where((a) => a.role == ExerciseMuscleRole.secondary)
              .toList();
          return AppSheet(
            title: 'Add "$name"',
            primary: PrimaryButton(
              label: 'Create and add',
              onPressed: primarySeed == null
                  ? null
                  : () => Navigator.pop(ctx, true),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.lg,
              children: [
                LabeledField(
                  label: 'Muscles worked',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.sm,
                    children: [
                      if (primarySeed == null)
                        Text(
                          'Pick 1 primary muscle (required) and optional '
                          'secondary muscles.',
                          style: t.body.copyWith(color: ctx.colors.textMuted),
                        )
                      else
                        Text(
                          [
                            '${primarySeed.muscle} (primary)',
                            for (final s in secondarySeeds) s.muscle,
                          ].join(' · '),
                          style: t.body,
                        ),
                      SecondaryButton(
                        label: assignments.isEmpty
                            ? 'Assign muscles'
                            : 'Edit muscles',
                        icon: Icons.tune_rounded,
                        onPressed: () async {
                          final result = await showMuscleAssignmentSheet(
                            ctx,
                            initial: assignments,
                          );
                          if (result != null) {
                            setDlgState(() => assignments = result);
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
                    onChanged: (m) => setDlgState(() => trackingMode = m),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (confirmed != true) return;
    final exercise = await widget.onCreateNew(name, assignments, trackingMode);
    if (exercise != null && sheetCtx.mounted) {
      Navigator.pop(sheetCtx, exercise);
    }
  }
}

// ── Edit exercise sheet ───────────────────────────────────────────────────────

class _ExerciseConfig {
  final int sets;
  final int repMin;
  final int repMax;
  final String notes;
  final bool isTimed;
  final int? restBetweenSetsSeconds;
  final int? restAfterExerciseSeconds;
  final double? targetRir;
  final String? videoUrl;
  const _ExerciseConfig({
    required this.sets,
    required this.repMin,
    required this.repMax,
    required this.notes,
    required this.isTimed,
    this.restBetweenSetsSeconds,
    this.restAfterExerciseSeconds,
    this.targetRir,
    this.videoUrl,
  });
}

class _EditExerciseSheet extends ConsumerStatefulWidget {
  final WodTemplateExercise entry;
  final Exercise exercise;
  final bool inCircuit;
  const _EditExerciseSheet({
    required this.entry,
    required this.exercise,
    this.inCircuit = false,
  });

  @override
  ConsumerState<_EditExerciseSheet> createState() => _EditExerciseSheetState();
}

class _EditExerciseSheetState extends ConsumerState<_EditExerciseSheet> {
  static const List<int> _steps = [
    10,
    20,
    30,
    45,
    60,
    90,
    120,
    150,
    180,
    210,
    240,
    270,
    300,
    360,
    420,
    480,
    540,
    600,
  ];

  static const List<String> _repItems = [
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '16',
    '17',
    '18',
    '19',
    '20',
    '21',
    '22',
    '23',
    '24',
    '25',
    '26',
    '27',
    '28',
    '29',
    '30',
    '35',
    '40',
    '45',
    '50',
  ];
  static const List<int> _repValues = [
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
    12,
    13,
    14,
    15,
    16,
    17,
    18,
    19,
    20,
    21,
    22,
    23,
    24,
    25,
    26,
    27,
    28,
    29,
    30,
    35,
    40,
    45,
    50,
  ];
  // Hardest → easiest, matching the RIR picker sheet's chip ordering.
  static const List<String> _rirItems = [
    'None',
    '0',
    '0.5',
    '1',
    '1.5',
    '2',
    '2.5',
    '3',
    '3.5',
    '4',
    '4.5',
    '5+',
  ];
  static const List<double?> _rirValues = [
    null,
    0,
    0.5,
    1,
    1.5,
    2,
    2.5,
    3,
    3.5,
    4,
    4.5,
    5,
  ];

  static int _nearestIdx(int seconds) {
    int best = 0;
    int bestDiff = (seconds - _steps[0]).abs();
    for (int i = 1; i < _steps.length; i++) {
      final diff = (seconds - _steps[i]).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = i;
      }
    }
    return best;
  }

  late int _sets;
  late int _durationIdx;
  late int _restBetweenSets;
  late int _restAfterExercise;
  late int _repMaxIndex;
  late int _rirIndex;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _videoUrlCtrl;

  @override
  void initState() {
    super.initState();
    _sets = widget.entry.targetSets;
    _restBetweenSets = widget.entry.restBetweenSetsSeconds ?? 90;
    _restAfterExercise = widget.entry.restSeconds ?? 90;

    if (widget.exercise.isTimedMode) {
      _durationIdx = _nearestIdx(widget.entry.repRangeMin);
    } else {
      _durationIdx = _nearestIdx(30);
    }

    // Find closest repMax in _repValues
    final repMax = widget.entry.repRangeMax.clamp(1, 50);
    _repMaxIndex = _repValues.indexWhere((v) => v >= repMax);
    if (_repMaxIndex < 0) _repMaxIndex = _repValues.length - 1;

    // Find RIR index
    final rir = effectiveRir(widget.entry.targetRir, widget.entry.targetRpe);
    if (rir == null) {
      _rirIndex = 0;
    } else {
      _rirIndex = _rirValues.indexWhere((v) => v == rir);
      if (_rirIndex < 0) _rirIndex = 0;
    }

    _notesCtrl = TextEditingController(text: widget.entry.notes ?? '');
    _videoUrlCtrl = TextEditingController(text: widget.entry.videoUrl ?? '');
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _videoUrlCtrl.dispose();
    super.dispose();
  }

  void _onSave() {
    final timed = widget.exercise.isTimedMode;
    final repMax = timed ? _steps[_durationIdx] : _repValues[_repMaxIndex];
    final repMin = timed ? repMax : (repMax * 0.8).round();
    Navigator.pop(
      context,
      _ExerciseConfig(
        sets: _sets,
        repMin: repMin,
        repMax: repMax,
        notes: _notesCtrl.text,
        // Passed through unchanged: the screen only rewrites the exercise's
        // legacy flag when this differs, which it never does from here.
        isTimed: widget.exercise.isTimed,
        restBetweenSetsSeconds: _restBetweenSets == 90
            ? null
            : _restBetweenSets,
        restAfterExerciseSeconds: _restAfterExercise == 90
            ? null
            : _restAfterExercise,
        targetRir: _rirValues[_rirIndex],
        videoUrl: _videoUrlCtrl.text.trim().isEmpty
            ? null
            : _videoUrlCtrl.text.trim(),
      ),
    );
  }

  Future<Exercise?> _createAndPickVariationExercise(
    String name,
    List<ExerciseMuscleSeed> muscles,
    ExerciseTrackingMode mode,
  ) async {
    final db = ref.read(databaseProvider);
    final primary = muscles
        .where((m) => m.role == ExerciseMuscleRole.primary)
        .map((m) => m.muscle)
        .firstOrNull;
    final category =
        (primary != null ? regionForMuscle(primary) : null) ??
        primary ??
        'Other';
    final id = await db.exercisesDao.insertExercise(
      ExercisesCompanion(
        name: Value(name),
        category: Value(category),
        isTimed: Value(mode == ExerciseTrackingMode.timed),
        trackingMode: Value(mode.dbValue),
      ),
    );
    await db.exercisesDao.setMusclesForExercise(id, muscles);
    ref.invalidate(exercisesProvider);
    ref.invalidate(exerciseMuscleMapProvider);
    final allExercises = await db.exercisesDao.getAllExercises();
    return allExercises.where((e) => e.id == id).firstOrNull;
  }

  Future<void> _showAddVariationPicker(
    List<Exercise> allExercises,
    List<Exercise> variations,
  ) async {
    final variationIds = variations.map((s) => s.id).toSet();
    final choices = allExercises
        .where(
          (e) => e.id != widget.exercise.id && !variationIds.contains(e.id),
        )
        .toList();
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showAppSheet<Exercise>(
      context,
      builder: (ctx) => _ExercisePickerSheet(
        title: 'Add variation',
        exercises: choices,
        onCreateNew: _createAndPickVariationExercise,
      ),
    );
    if (picked == null || !mounted) return;
    await ref
        .read(databaseProvider)
        .exerciseVariationsDao
        .addVariation(widget.exercise.id, picked.id);
    if (!mounted) return;
    ref.invalidate(variationsForExerciseProvider(widget.exercise.id));
    messenger.showSnackBar(
      SnackBar(content: Text('${picked.name} added as a variation')),
    );
  }

  Future<void> _removeVariation(Exercise variation) async {
    await ref
        .read(databaseProvider)
        .exerciseVariationsDao
        .removeVariation(widget.exercise.id, variation.id);
    if (!mounted) return;
    ref.invalidate(variationsForExerciseProvider(widget.exercise.id));
  }

  Widget _buildVariationsSection() {
    final t = context.type;
    final allExercisesAsync = ref.watch(exercisesProvider);
    final variationsAsync = ref.watch(
      variationsForExerciseProvider(widget.exercise.id),
    );
    final allExercises = allExercisesAsync.valueOrNull ?? const <Exercise>[];

    return variationsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Could not load variations: $e',
        style: t.meta.copyWith(color: context.colors.danger),
      ),
      data: (variations) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Variations', style: t.meta)),
              TextAction(
                label: 'Add',
                icon: Icons.add_rounded,
                dense: true,
                onPressed: allExercisesAsync.hasValue
                    ? () => _showAddVariationPicker(allExercises, variations)
                    : null,
              ),
            ],
          ),
          if (variations.isEmpty)
            Text(
              'No variations yet.',
              style: t.body.copyWith(color: context.colors.textMuted),
            )
          else
            for (final variation in variations)
              ListRow(
                title: variation.name,
                subtitle: variation.category,
                trailing: IconAction.bare(
                  icon: Icons.close_rounded,
                  tooltip: 'Remove ${variation.name}',
                  onPressed: () => _removeVariation(variation),
                ),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final timed = exercise.isTimedMode;
    return AppSheet(
      title: exercise.name,
      subtitle: exercise.category,
      primary: PrimaryButton(label: 'Save', onPressed: _onSave),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          // Sets (circuit exercises follow the circuit's rounds)
          if (!widget.inCircuit)
            LabeledField(
              label: 'Sets',
              child: ValueField(
                value: '$_sets',
                unit: _sets == 1 ? 'set' : 'sets',
                semanticLabel: 'Sets',
                onDecrement: _sets > 1 ? () => setState(() => _sets--) : null,
                onIncrement: _sets < 10 ? () => setState(() => _sets++) : null,
              ),
            ),

          // Duration, or target reps and RIR
          if (timed)
            LabeledField(
              label: 'Duration',
              child: WheelPicker(
                height: 176,
                columns: [
                  WheelColumn(
                    itemCount: _steps.length,
                    width: 120,
                    label: (i) => formatSeconds(_steps[i]),
                    initialIndex: _durationIdx,
                    onChanged: (i) => _durationIdx = i,
                  ),
                ],
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.xs,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.md,
                  children: [
                    Expanded(
                      child: LabeledField(
                        label: 'Target reps',
                        child: WheelPicker(
                          height: 176,
                          unit: 'reps',
                          columns: [
                            WheelColumn(
                              itemCount: _repItems.length,
                              width: 64,
                              label: (i) => _repItems[i],
                              initialIndex: _repMaxIndex,
                              onChanged: (i) => _repMaxIndex = i,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: LabeledField(
                        label: 'Target RIR',
                        hint: 'optional',
                        child: WheelPicker(
                          height: 176,
                          columns: [
                            WheelColumn(
                              itemCount: _rirItems.length,
                              width: 88,
                              label: (i) => _rirItems[i],
                              initialIndex: _rirIndex,
                              onChanged: (i) => _rirIndex = i,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Most working sets use 1–3 RIR.',
                  style: context.type.meta,
                ),
              ],
            ),

          // Rests (circuit exercises use the circuit's rests)
          if (!widget.inCircuit)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.md,
              children: [
                Expanded(
                  child: LabeledField(
                    label: 'Rest between sets',
                    child: _RestField(
                      value: _restBetweenSets,
                      semanticLabel: 'Rest between sets',
                      onChanged: (v) => setState(() => _restBetweenSets = v),
                    ),
                  ),
                ),
                Expanded(
                  child: LabeledField(
                    label: 'Rest after exercise',
                    child: _RestField(
                      value: _restAfterExercise,
                      allowZero: true,
                      semanticLabel: 'Rest after exercise',
                      onChanged: (v) => setState(() => _restAfterExercise = v),
                    ),
                  ),
                ),
              ],
            ),

          LabeledField(
            label: 'Reference video',
            hint: 'optional',
            child: TextField(
              controller: _videoUrlCtrl,
              keyboardType: TextInputType.url,
              style: context.type.body,
              decoration: const InputDecoration(
                hintText: 'Paste a YouTube URL',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(AppSpace.md),
                  child: YouTubeMark(),
                ),
                prefixIconConstraints: BoxConstraints(
                  minWidth: 44,
                  minHeight: 44,
                ),
              ),
            ),
          ),

          LabeledField(
            label: 'Coaching note',
            hint: 'optional',
            child: TextField(
              controller: _notesCtrl,
              maxLines: 4,
              minLines: 3,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: context.type.body,
              decoration: const InputDecoration(
                hintText: 'e.g. pause 1 s at chest',
              ),
            ),
          ),

          _buildVariationsSection(),
        ],
      ),
    );
  }
}
