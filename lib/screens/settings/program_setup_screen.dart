import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/app_database.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../providers/next_workout_provider.dart';
import '../../providers/program_providers.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../reports/weekly_muscle_report_screen.dart';
import 'widgets/program_widgets.dart';
import 'wod_exercise_setup_screen.dart';
import 'wod_setup_screen.dart';

class ProgramSetupScreen extends ConsumerStatefulWidget {
  final Program? existingProgram;
  final bool initialReadOnly;
  const ProgramSetupScreen({
    super.key,
    this.existingProgram,
    this.initialReadOnly = true,
  });

  @override
  ConsumerState<ProgramSetupScreen> createState() => _ProgramSetupScreenState();
}

class _ProgramSetupScreenState extends ConsumerState<ProgramSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _durationCtrl;
  int? _phaseId;
  bool _saving = false;
  bool _readOnly = false;

  bool get _isEditing => widget.existingProgram != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existingProgram?.name ?? '');
    _durationCtrl = TextEditingController(text: '12');
    _readOnly = _isEditing ? widget.initialReadOnly : false;
    if (_isEditing) _loadPhaseId();
  }

  Future<void> _loadPhaseId() async {
    final db = ref.read(databaseProvider);
    final phases = await db.programsDao.getPhasesForProgram(
      widget.existingProgram!.id,
    );
    if (phases.isEmpty || !mounted) return;

    // Programs are single-phase for now. Zero out any extra phases so they
    // don't inflate week totals. We keep the rows (and their WODs) intact so
    // the phase feature can be revived later without data loss.
    for (int i = 1; i < phases.length; i++) {
      final p = phases[i];
      await db.programsDao.updatePhase(
        ProgramPhasesCompanion(
          id: Value(p.id),
          programId: Value(p.programId),
          phaseNumber: Value(p.phaseNumber),
          name: Value(p.name),
          durationWeeks: const Value(0),
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _phaseId = phases.first.id;
      _durationCtrl.text = phases.first.durationWeeks.toString();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final db = ref.read(databaseProvider);
    final weeks = int.tryParse(_durationCtrl.text.trim()) ?? 12;

    if (_isEditing) {
      await db.programsDao.updateProgram(
        ProgramsCompanion(
          id: Value(widget.existingProgram!.id),
          name: Value(_nameCtrl.text.trim()),
          status: Value(widget.existingProgram!.status),
        ),
      );
      if (_phaseId != null) {
        // Update the primary phase with the user-specified duration.
        await db.programsDao.updatePhase(
          ProgramPhasesCompanion(
            id: Value(_phaseId!),
            programId: Value(widget.existingProgram!.id),
            phaseNumber: const Value(1),
            name: const Value('Main'),
            durationWeeks: Value(weeks),
          ),
        );
        // Zero out every other phase so they never contribute to week totals.
        final allPhases = await db.programsDao.getPhasesForProgram(
          widget.existingProgram!.id,
        );
        for (final p in allPhases) {
          if (p.id == _phaseId) continue;
          await db.programsDao.updatePhase(
            ProgramPhasesCompanion(
              id: Value(p.id),
              programId: Value(p.programId),
              phaseNumber: Value(p.phaseNumber),
              name: Value(p.name),
              durationWeeks: const Value(0),
            ),
          );
        }
        ref.invalidate(currentProgramWeekProvider);
      }
      ref.invalidate(allProgramsProvider);
      ref.invalidate(activeProgramProvider);
      if (mounted) {
        setState(() => _saving = false);
        Navigator.of(context).pop();
      }
    } else {
      // New program — create as draft (status = 2) with one hidden phase
      final programId = await db.programsDao.insertProgram(
        ProgramsCompanion(
          name: Value(_nameCtrl.text.trim()),
          status: const Value(2),
        ),
      );
      final phaseId = await db.programsDao.insertPhase(
        ProgramPhasesCompanion(
          programId: Value(programId),
          phaseNumber: const Value(1),
          name: const Value('Main'),
          durationWeeks: Value(weeks),
        ),
      );
      ref.invalidate(allProgramsProvider);
      ref.invalidate(activeProgramProvider);
      if (mounted) {
        Navigator.of(
          context,
        ).pushReplacement(glassRoute(WodSetupScreen(phaseId: phaseId)));
      }
    }
  }

  Future<void> _activate() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Activate program?',
      message:
          'This will set this program as active. Any currently active '
          'program will be deactivated.',
      confirmLabel: 'Activate',
    );
    if (confirmed != true || !mounted) return;

    final db = ref.read(databaseProvider);
    final allPrograms = await db.programsDao.getAllPrograms();
    for (final p in allPrograms) {
      if (p.status == 0) {
        await db.programsDao.updateProgramStatus(p.id, 2);
      }
    }
    await db.programsDao.updateProgramStatus(widget.existingProgram!.id, 0);

    ref.invalidate(allProgramsProvider);
    ref.invalidate(activeProgramProvider);

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _restart() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Restart program?',
      message:
          'This will delete all logged sessions and sets for '
          '"${widget.existingProgram!.name}". '
          'Your program setup (exercises and workouts) is kept. '
          'Progress resets to Week 1, WOD 1. This cannot be undone.',
      confirmLabel: 'Restart',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;

    final db = ref.read(databaseProvider);
    final sessions = await db.sessionsDao.getSessionsForProgram(
      widget.existingProgram!.id,
    );
    for (final session in sessions) {
      await db.setsDao.deleteSetsForSession(session.id);
      await db.sessionsDao.deleteSession(session.id);
    }

    ref.invalidate(nextWodProvider);
    ref.invalidate(activeProgramProvider);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Program restarted — back to Week 1.')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final program = widget.existingProgram;
    final isActive = _isEditing && program!.status == 0;
    final isDraft = _isEditing && program!.status == 2;
    final title = _isEditing ? program!.name : 'New program';
    final meta = [
      if (isActive) 'Active',
      if (_readOnly && _phaseId != null) '${_durationCtrl.text} weeks',
    ].join(' · ');

    final Widget? trailing;
    if (_saving) {
      trailing = const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (_readOnly) {
      trailing = TextAction(
        label: 'Edit',
        large: true,
        onPressed: () => setState(() => _readOnly = false),
      );
    } else {
      trailing = null;
    }

    // One white button: Done while editing, Activate on a draft's overview.
    final Widget? primary = !_readOnly
        ? PrimaryButton(label: 'Done', onPressed: _saving ? null : _save)
        : isDraft
        ? PrimaryButton(
            label: 'Activate this program',
            icon: Icons.play_arrow_rounded,
            onPressed: _activate,
          )
        : null;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: title,
            meta: meta.isEmpty ? null : meta,
            trailing: trailing,
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: Form(
                key: _formKey,
                child: ListView(
                  // Without a pinned button the list clears the gesture bar.
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    AppSpace.xs,
                    AppSpace.gutter,
                    AppSpace.xl +
                        (primary == null
                            ? MediaQuery.paddingOf(context).bottom
                            : 0),
                  ),
                  children: [
                    // ── Name and length (edit mode) ───────────────────────
                    if (!_readOnly) ...[
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppSpace.md,
                          children: [
                            LabeledField(
                              label: 'Name',
                              child: TextFormField(
                                controller: _nameCtrl,
                                textCapitalization: TextCapitalization.words,
                                style: context.type.body,
                                decoration: const InputDecoration(
                                  hintText: 'e.g. 12-week PPL',
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Enter a name'
                                    : null,
                              ),
                            ),
                            LabeledField(
                              label: 'Duration',
                              child: WeeksField(
                                weeks: int.tryParse(_durationCtrl.text) ?? 12,
                                onChanged: (w) =>
                                    setState(() => _durationCtrl.text = '$w'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                    ],

                    // ── Workouts ──────────────────────────────────────────
                    GroupLabel(
                      'Workouts',
                      trailing: _phaseId == null
                          ? null
                          : TextAction(
                              label: 'Analyze volume',
                              icon: Icons.radar_rounded,
                              onPressed: _openVolumeReport,
                            ),
                    ),
                    if (_phaseId != null)
                      _WodList(phaseId: _phaseId!, readOnly: _readOnly)
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Save the program first to add workouts.',
                          style: context.type.meta,
                        ),
                      ),

                    // ── Activate (draft, while editing) ───────────────────
                    if (isDraft && !_readOnly) ...[
                      const SizedBox(height: AppSpace.xl),
                      SecondaryButton(
                        label: 'Activate this program',
                        icon: Icons.play_arrow_rounded,
                        onPressed: _activate,
                      ),
                    ],

                    // ── Restart (active program) ──────────────────────────
                    if (isActive) ...[
                      const SizedBox(height: AppSpace.xl),
                      SecondaryButton.destructive(
                        label: 'Restart program',
                        icon: Icons.restart_alt_rounded,
                        onPressed: _restart,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (primary != null)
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
                  child: primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openVolumeReport() {
    ref.invalidate(phaseMuscleVolumeProvider(_phaseId!));
    Navigator.of(context).push(
      glassRoute(
        WeeklyMuscleReportScreen(
          phaseId: _phaseId!,
          programName: _nameCtrl.text.trim().isNotEmpty
              ? _nameCtrl.text.trim()
              : null,
        ),
      ),
    );
  }
}

// ── WOD list ──────────────────────────────────────────────────────────────────

class _WodList extends ConsumerStatefulWidget {
  final int phaseId;
  final bool readOnly;
  const _WodList({required this.phaseId, required this.readOnly});

  @override
  ConsumerState<_WodList> createState() => _WodListState();
}

class _WodListState extends ConsumerState<_WodList> {
  List<WodTemplate>? _wods;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final wods = await ref
        .read(databaseProvider)
        .programsDao
        .getWodTemplatesForPhase(widget.phaseId);
    if (mounted) setState(() => _wods = wods);
  }

  Future<void> _addWod() async {
    final nameCtrl = TextEditingController(
      text: 'WOD ${(_wods?.length ?? 0) + 1}',
    );
    const int restSeconds = 90;
    final confirmed = await showWorkoutNameDialog(
      context,
      title: 'New workout',
      controller: nameCtrl,
      confirmLabel: 'Add',
      hint: 'e.g. WOD 1 – Push',
    );
    if (confirmed != true || !mounted) return;

    final db = ref.read(databaseProvider);
    final wods = _wods ?? [];
    final id = await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(widget.phaseId),
        wodNumber: Value(wods.length + 1),
        name: Value(nameCtrl.text.trim()),
        restSeconds: const Value(restSeconds),
      ),
    );
    await _load();
    ref.invalidate(wodTemplatesForPhaseProvider(widget.phaseId));
    ref.invalidate(nextWodProvider);
    if (mounted) {
      await Navigator.of(
        context,
      ).push(glassRoute(WodExerciseSetupScreen(wodTemplateId: id)));
      // The new workout's card read its (empty) exercise list before the
      // exercises were added: refresh it, as the edit button does.
      ref.invalidate(wodTemplateExercisesProvider(id));
      ref.invalidate(wodCircuitGroupsProvider(id));
    }
  }

  Future<bool> _confirmDelete(WodTemplate wod) async =>
      await showAppConfirm(
        context,
        title: 'Delete workout?',
        message:
            'Delete "${wod.name}"? Its exercises will be removed. '
            'Logged sessions are kept in History.',
        confirmLabel: 'Delete',
        destructive: true,
      ) ==
      true;

  Future<void> _deleteWod(WodTemplate wod) async {
    if (await _confirmDelete(wod) && mounted) await _performDelete(wod);
  }

  /// Removes [wod] from the list at once (a swiped card must leave the tree
  /// in the same frame), then from the database.
  Future<void> _performDelete(WodTemplate wod) async {
    final wods = List<WodTemplate>.from(_wods!)
      ..removeWhere((w) => w.id == wod.id);
    setState(() => _wods = wods);
    await ref.read(databaseProvider).programsDao.deleteWodTemplate(wod.id);
    // A half-logged session of a deleted workout can never be resumed.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('workout_progress_${wod.id}');
    } catch (_) {}
    await _renumber(wods);
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final wods = List<WodTemplate>.from(_wods!);
    final item = wods.removeAt(oldIndex);
    wods.insert(newIndex, item);
    setState(() => _wods = wods);
    await _renumber(wods);
  }

  /// Writes `wodNumber` 1…n in list order.
  Future<void> _renumber(List<WodTemplate> wods) async {
    final db = ref.read(databaseProvider);
    for (int i = 0; i < wods.length; i++) {
      await db.programsDao.updateWodTemplate(
        WodTemplatesCompanion(
          id: Value(wods[i].id),
          phaseId: Value(wods[i].phaseId),
          wodNumber: Value(i + 1),
          name: Value(wods[i].name),
          notes: Value(wods[i].notes),
        ),
      );
    }
    ref.invalidate(wodTemplatesForPhaseProvider(widget.phaseId));
    ref.invalidate(nextWodProvider);
  }

  /// While editing, a card swiped to the left asks, then deletes.
  Widget _swipeToDelete(WodTemplate wod, Widget card) {
    if (widget.readOnly) return card;
    final c = context.colors;
    return Dismissible(
      key: ValueKey('dismiss-${wod.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(wod),
      onDismissed: (_) => _performDelete(wod),
      background: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: ColoredBox(
          color: c.wash(c.danger),
          child: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpace.card),
              child: Icon(Icons.delete_outline_rounded, color: c.danger),
            ),
          ),
        ),
      ),
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sync from provider after external edits (e.g. returning from WodSetupScreen)
    // Only settled data: a refreshing provider still carries the old list,
    // which would put a just-deleted workout back.
    ref.listen(wodTemplatesForPhaseProvider(widget.phaseId), (_, next) {
      if (next case AsyncData(:final value, isLoading: false) when mounted) {
        setState(() => _wods = value);
      }
    });

    final wods = _wods;
    if (wods == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: LinearProgressIndicator(),
      );
    }
    if (wods.isEmpty) {
      return AppCard(
        child: EmptyState.inline(
          icon: Icons.fitness_center_rounded,
          title: widget.readOnly
              ? 'No workouts in this program'
              : 'No workouts yet',
          message: widget.readOnly ? null : 'Add your first workout',
          action: widget.readOnly
              ? null
              : TextAction(
                  label: 'New workout',
                  icon: Icons.add_rounded,
                  onPressed: _addWod,
                ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          proxyDecorator: (child, _, _) =>
              Material(type: MaterialType.transparency, child: child),
          onReorder: widget.readOnly ? (a, b) {} : _onReorder,
          children: [
            for (int i = 0; i < wods.length; i++)
              Padding(
                key: ValueKey(wods[i].id),
                padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                child: _swipeToDelete(
                  wods[i],
                  _WodTile(
                    wod: wods[i],
                    phaseId: widget.phaseId,
                    readOnly: widget.readOnly,
                    dragIndex: widget.readOnly ? null : i,
                    onDelete: () => _deleteWod(wods[i]),
                  ),
                ),
              ),
          ],
        ),
        if (!widget.readOnly)
          SecondaryButton(
            label: 'New workout',
            icon: Icons.add_rounded,
            onPressed: _addWod,
          ),
      ],
    );
  }
}

// ── WOD card with exercise summary ───────────────────────────────────────────

/// A workout as a card: its name (tap to rename while editing) and one
/// line per exercise with the compact prescription on the right. Circuits
/// are grouped under an in-card [GroupLabel] after a hairline.
class _WodTile extends ConsumerStatefulWidget {
  final WodTemplate wod;
  final int phaseId;
  final bool readOnly;
  final int? dragIndex;
  final VoidCallback onDelete;
  const _WodTile({
    required this.wod,
    required this.phaseId,
    required this.readOnly,
    required this.onDelete,
    this.dragIndex,
  });

  @override
  ConsumerState<_WodTile> createState() => _WodTileState();
}

class _WodTileState extends ConsumerState<_WodTile> {
  bool _editing = false;
  late final TextEditingController _nameCtrl;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.wod.name);
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _editing) _saveName();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final newName = _nameCtrl.text.trim();
    if (newName.isEmpty) {
      _nameCtrl.text = widget.wod.name;
      setState(() => _editing = false);
      return;
    }
    setState(() => _editing = false);
    await ref
        .read(databaseProvider)
        .programsDao
        .updateWodTemplate(
          WodTemplatesCompanion(
            id: Value(widget.wod.id),
            phaseId: Value(widget.wod.phaseId),
            wodNumber: Value(widget.wod.wodNumber),
            name: Value(newName),
            notes: Value(widget.wod.notes),
          ),
        );
    ref.invalidate(wodTemplatesForPhaseProvider(widget.phaseId));
  }

  void _openExercises() {
    Navigator.of(context)
        .push(glassRoute(WodExerciseSetupScreen(wodTemplateId: widget.wod.id)))
        .then((_) {
          ref.invalidate(wodTemplateExercisesProvider(widget.wod.id));
          ref.invalidate(wodCircuitGroupsProvider(widget.wod.id));
        });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final templateExercisesAsync = ref.watch(
      wodTemplateExercisesProvider(widget.wod.id),
    );
    final circuitGroupsAsync = ref.watch(
      wodCircuitGroupsProvider(widget.wod.id),
    );
    final allExercisesAsync = ref.watch(exercisesProvider);

    final exerciseMap = <int, Exercise>{};
    for (final e in allExercisesAsync.valueOrNull ?? <Exercise>[]) {
      exerciseMap[e.id] = e;
    }
    final templateExercises = templateExercisesAsync.valueOrNull ?? [];
    final circuitGroups = circuitGroupsAsync.valueOrNull ?? [];

    // Group exercises by groupId
    final standaloneExercises = templateExercises
        .where((te) => te.groupId == null)
        .toList();
    final circuitExMap = <int, List<WodTemplateExercise>>{};
    for (final te in templateExercises) {
      if (te.groupId != null) {
        circuitExMap.putIfAbsent(te.groupId!, () => []).add(te);
      }
    }

    final isLoading =
        templateExercisesAsync.isLoading && templateExercises.isEmpty;
    final isEmpty =
        !isLoading && templateExercises.isEmpty && circuitGroups.isEmpty;

    // Standalone exercises and circuits, in workout order.
    final wodLevelItems = <({int sortOrder, bool isCircuit, dynamic data})>[];
    for (final te in standaloneExercises) {
      wodLevelItems.add((sortOrder: te.sortOrder, isCircuit: false, data: te));
    }
    for (final g in circuitGroups) {
      wodLevelItems.add((sortOrder: g.sortOrder, isCircuit: true, data: g));
    }
    wodLevelItems.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final count = templateExercises.length;
    final subtitle = isLoading || isEmpty
        ? null
        : (count == 1 ? '1 exercise' : '$count exercises');

    final Widget name;
    if (_editing) {
      name = TextField(
        controller: _nameCtrl,
        focusNode: _focusNode,
        style: t.headline,
        decoration: const InputDecoration(isDense: true),
        onSubmitted: (_) => _saveName(),
      );
    } else {
      final text = Text(
        widget.wod.name,
        style: t.headline,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      );
      name = widget.readOnly
          ? text
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _editing = true);
                Future.microtask(() => _focusNode.requestFocus());
              },
              child: Semantics(button: true, hint: 'Rename', child: text),
            );
    }

    return AppCard(
      padding: EdgeInsets.fromLTRB(
        widget.dragIndex != null ? AppSpace.xs : AppSpace.card,
        AppSpace.md,
        AppSpace.xs,
        AppSpace.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header: handle, name, edit ───────────────────────────────
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                if (widget.dragIndex != null)
                  DragHandle(index: widget.dragIndex!),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      name,
                      if (subtitle != null && !_editing)
                        Text(subtitle, style: t.meta),
                    ],
                  ),
                ),
                if (!widget.readOnly) ...[
                  IconAction.bare(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit exercises',
                    onPressed: _openExercises,
                  ),
                  IconAction.bare(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Delete workout',
                    onPressed: widget.onDelete,
                  ),
                ] else
                  const SizedBox(width: AppSpace.md),
              ],
            ),
          ),

          // ── Exercises ────────────────────────────────────────────────
          Padding(
            padding: EdgeInsets.only(
              left: widget.dragIndex != null ? 40 : 0,
              right: AppSpace.md,
              top: AppSpace.sm,
            ),
            child: isLoading
                ? const LinearProgressIndicator()
                : isEmpty
                ? Text(
                    widget.readOnly ? 'No exercises' : 'No exercises yet',
                    style: t.meta,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, item) in wodLevelItems.indexed)
                        if (item.isCircuit)
                          _circuitBlock(
                            item.data as WodExerciseGroup,
                            exerciseMap,
                            circuitExMap,
                            first: i == 0,
                            last: i == wodLevelItems.length - 1,
                          )
                        else
                          _exerciseRow(
                            item.data as WodTemplateExercise,
                            exerciseMap,
                          ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _exerciseRow(
    WodTemplateExercise te,
    Map<int, Exercise> exerciseMap, {
    bool inCircuit = false,
  }) {
    final t = context.type;
    final exercise = exerciseMap[te.exerciseId];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              exercise?.name ?? '…',
              style: t.body,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            compactPrescription(te, exercise, sets: !inCircuit),
            style: t.meta,
          ),
        ],
      ),
    );
  }

  Widget _circuitBlock(
    WodExerciseGroup group,
    Map<int, Exercise> exerciseMap,
    Map<int, List<WodTemplateExercise>> circuitExMap, {
    required bool first,
    required bool last,
  }) {
    final exercises = circuitExMap[group.id] ?? [];
    // A hairline sets the circuit apart from the exercises around it.
    return Padding(
      padding: EdgeInsets.only(
        top: first ? 0 : AppSpace.xs,
        bottom: last ? 0 : AppSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!first) const Divider(height: AppSpace.sm),
          GroupLabel.inCard(
            circuitName(group.name),
            trailing: Text(
              group.rounds == 1 ? '1 round' : '${group.rounds} rounds',
              style: context.type.meta,
            ),
          ),
          for (final te in exercises)
            _exerciseRow(te, exerciseMap, inCircuit: true),
          if (!last) const Divider(height: AppSpace.md),
        ],
      ),
    );
  }
}
