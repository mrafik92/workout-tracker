import 'dart:async';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/database_provider.dart';
import '../../providers/fasted_training_providers.dart';
import '../../providers/session_providers.dart';
import '../../services/feature_flags.dart';
import '../../services/personal_record_detection.dart';
import '../../utils/rir_conversion.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/ui/ui.dart';
import '../log/widgets/rir_sheet.dart' show RirGrid;
import '../records/widgets/records_format.dart';

/// One logged session: a stats card, then one card per exercise with its
/// sets. Long-press a set to edit or delete it.
class SessionDetailScreen extends ConsumerStatefulWidget {
  final WorkoutSession session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  ConsumerState<SessionDetailScreen> createState() =>
      _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  Map<int, Exercise> _exerciseMap = {};
  bool _exercisesLoaded = false;
  double? _priorVolume;
  int? _pressedSetId;

  @override
  void initState() {
    super.initState();
    _loadExercises();
  }

  Future<void> _loadExercises() async {
    final db = ref.read(databaseProvider);
    // Past sets may reference an archived exercise (soft-deleted but its
    // history preserved) — use the unfiltered query so its name still
    // resolves here instead of showing blank/unknown.
    final exercises = await db.exercisesDao.getAllExercisesIncludingArchived();
    final prior = await db.setsDao.getVolumeForPriorSession(
      widget.session.workoutName,
      widget.session.date,
    );
    setState(() {
      _exerciseMap = {for (final e in exercises) e.id: e};
      _priorVolume = prior;
      _exercisesLoaded = true;
    });
  }

  void _clearPressed() {
    if (_pressedSetId != null) setState(() => _pressedSetId = null);
  }

  Future<void> _deleteSet(BuildContext ctx, int setId) async {
    final confirmed = await showAppConfirm(
      ctx,
      title: 'Delete set?',
      message: 'Remove this set from the session?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    await ref.read(databaseProvider).setsDao.deleteSet(setId);
    setState(() => _pressedSetId = null);
  }

  void _openEditSheet(BuildContext ctx, WorkoutSet set) {
    final exercise = _exerciseMap[set.exerciseId];
    showAppSheet<void>(
      ctx,
      builder: (_) => _EditSetSheet(
        set: set,
        exerciseName: exercise?.name ?? 'Exercise',
        mode: exercise?.mode ?? ExerciseTrackingMode.weightedReps,
        onSaved: () {
          ref
              .read(databaseProvider)
              .setsDao
              .getVolumeForPriorSession(
                  widget.session.workoutName, widget.session.date)
              .then((v) {
            if (mounted) setState(() => _priorVolume = v);
          });
        },
        onPersonalRecord: (weightKg, reps, oldWeightKg) async {
          if (!mounted) return;
          unawaited(HapticFeedback.heavyImpact());
          await showPrOverlay(
            context,
            exerciseName: exercise?.name ?? 'Exercise',
            newWeightKg: weightKg,
            reps: reps,
            oldWeightKg: oldWeightKg,
          );
        },
      ),
    );
    setState(() => _pressedSetId = null);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final setsAsync = ref.watch(setsForSessionProvider(session.id));
    final fasted = ref.watch(featureEnabledProvider(AppFeature.fasting))
        ? session.fastedMinutes
        : null;

    return GestureDetector(
      onTap: _clearPressed,
      child: Scaffold(
        body: Column(
          children: [
            ScreenHeader.pushed(
              title: session.workoutName,
              meta: [
                _formatDate(session.date),
                if (fasted != null) fastedLabel(fasted),
              ].join(' · '),
            ),
            Expanded(
              child: setsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Text('Error: $e', style: context.type.meta),
                ),
                data: (sets) {
                  if (!_exercisesLoaded) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (sets.isEmpty) {
                    return const Center(
                      child: EmptyState(
                        icon: Icons.fitness_center_rounded,
                        title: 'No sets recorded for this session.',
                      ),
                    );
                  }
                  final groups = _buildGroups(sets);
                  final prSetIds = _prSetIds(sets);
                  final prCount = ref
                          .watch(allSessionStatsProvider)
                          .asData
                          ?.value[session.id]
                          ?.prCount ??
                      0;
                  return MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        0,
                        AppSpace.gutter,
                        MediaQuery.of(context).padding.bottom + AppSpace.xl,
                      ),
                      itemCount: groups.length + 2,
                      itemBuilder: (_, i) {
                        if (i == 0) {
                          return _StatsCard(
                            sets: sets,
                            session: session,
                            priorVolume: _priorVolume,
                            prCount: prCount,
                          );
                        }
                        if (i == 1) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpace.xs,
                              AppSpace.lg,
                              AppSpace.xs,
                              AppSpace.sm,
                            ),
                            child: Text(
                              'Long-press any set to edit or delete',
                              style: context.type.meta,
                            ),
                          );
                        }
                        final group = groups[i - 2];
                        return Padding(
                          padding: const EdgeInsets.only(
                            bottom: AppSpace.cardGap,
                          ),
                          child: _ExerciseCard(
                            group: group,
                            prSetIds: prSetIds,
                            pressedSetId: _pressedSetId,
                            onLongPress: (id) =>
                                setState(() => _pressedSetId = id),
                            onEdit: (set) => _openEditSheet(context, set),
                            onDelete: (id) => _deleteSet(context, id),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_ExerciseGroup> _buildGroups(List<WorkoutSet> sets) {
    final seen = <int>[];
    final grouped = <int, List<WorkoutSet>>{};
    for (final s in sets) {
      if (!grouped.containsKey(s.exerciseId)) {
        seen.add(s.exerciseId);
        grouped[s.exerciseId] = [];
      }
      grouped[s.exerciseId]!.add(s);
    }
    return seen.map((id) {
      final ex = _exerciseMap[id];
      return _ExerciseGroup(
        exerciseId: id,
        name: ex?.name ?? 'Unknown',
        mode: ex?.mode ?? ExerciseTrackingMode.weightedReps,
        sets: grouped[id]!,
      );
    }).toList();
  }

  /// The sets that carry the gold PR badge: per exercise, the first set at
  /// that exercise's all-time record ([SetsDao.watchRecordByExercise]: top
  /// weight, most reps or longest hold by tracking mode, archived exercises
  /// included). The session's PR count in [SetsDao.getAllSessionStats] uses
  /// the same rule, so the badges add up to the PRs stat.
  Set<int> _prSetIds(List<WorkoutSet> sets) {
    final records = ref.watch(recordByExerciseProvider).asData?.value;
    if (records == null) return const {};
    final ids = <int>{};
    final marked = <int>{};
    for (final s in sets) {
      if (marked.contains(s.exerciseId)) continue;
      final mode =
          _exerciseMap[s.exerciseId]?.mode ?? ExerciseTrackingMode.weightedReps;
      final value = recordValueOf(s, mode);
      // Exact: the record is one of the stored values.
      if (value > 0 && value == records[s.exerciseId]) {
        ids.add(s.id);
        marked.add(s.exerciseId);
      }
    }
    return ids;
  }
}

// ─── Stats card ───────────────────────────────────────────────────────────────

/// Volume (with its change against the last session of the same workout),
/// then sets, average RIR, PRs and exercises.
class _StatsCard extends StatelessWidget {
  final List<WorkoutSet> sets;
  final WorkoutSession session;
  final double? priorVolume;
  final int prCount;
  const _StatsCard({
    required this.sets,
    required this.session,
    this.priorVolume,
    required this.prCount,
  });

  @override
  Widget build(BuildContext context) {
    double totalVolume = 0;
    double rirSum = 0;
    int rirCount = 0;
    final exerciseIds = <int>{};
    for (final s in sets) {
      totalVolume += s.weightKg * s.reps;
      final rir = effectiveRir(s.rir, s.rpe);
      if (rir != null) {
        rirSum += rir;
        rirCount++;
      }
      exerciseIds.add(s.exerciseId);
    }
    final avgRir = rirCount > 0 ? rirSum / rirCount : null;

    Delta? delta;
    final prior = priorVolume;
    if (prior != null && prior > 0 && totalVolume > 0) {
      delta = Delta.of(
        (totalVolume - prior) / prior * 100,
        suffix: '%',
        decimals: 0,
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(label: 'Volume', trailing: delta),
          StatBlock(
            value: fmtThousands(totalVolume),
            unit: 'kg',
            caption: delta != null ? 'vs last ${session.workoutName}' : null,
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  label: 'Sets',
                  value: '${sets.length}',
                  small: true,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'Avg RIR',
                  value: avgRir != null ? fmtRir(avgRir) : '–',
                  small: true,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'PRs',
                  value: prCount > 0 ? '$prCount' : '–',
                  small: true,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'Exercises',
                  value: '${exerciseIds.length}',
                  small: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Exercise cards / set rows ────────────────────────────────────────────────

class _ExerciseGroup {
  final int exerciseId;
  final String name;
  final ExerciseTrackingMode mode;
  final List<WorkoutSet> sets;
  _ExerciseGroup({
    required this.exerciseId,
    required this.name,
    required this.mode,
    required this.sets,
  });
}

class _ExerciseCard extends StatelessWidget {
  final _ExerciseGroup group;
  final Set<int> prSetIds;
  final int? pressedSetId;
  final void Function(int setId) onLongPress;
  final void Function(WorkoutSet set) onEdit;
  final void Function(int setId) onDelete;
  const _ExerciseCard({
    required this.group,
    required this.prSetIds,
    required this.pressedSetId,
    required this.onLongPress,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.card,
        AppSpace.card,
        AppSpace.card,
        AppSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(group.name, style: context.type.headline),
          const SizedBox(height: AppSpace.xs),
          for (final s in group.sets)
            _SetRow(
              set: s,
              mode: group.mode,
              isPr: prSetIds.contains(s.id),
              isPressed: pressedSetId == s.id,
              onLongPress: () => onLongPress(s.id),
              onEdit: () => onEdit(s),
              onDelete: () => onDelete(s.id),
            ),
        ],
      ),
    );
  }
}

/// One logged set: number, the result ("62.5 kg × 8", "12 reps" or
/// "0:45"), RIR as muted text and a gold badge on a PR set. Long-press
/// shows Edit and Delete underneath.
class _SetRow extends StatelessWidget {
  final WorkoutSet set;
  final ExerciseTrackingMode mode;
  final bool isPr;
  final bool isPressed;
  final VoidCallback onLongPress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _SetRow({
    required this.set,
    required this.mode,
    required this.isPr,
    required this.isPressed,
    required this.onLongPress,
    required this.onEdit,
    required this.onDelete,
  });

  String get _result => switch (mode) {
        ExerciseTrackingMode.timed => fmtSeconds(set.durationSeconds ?? 0),
        ExerciseTrackingMode.bodyweightReps => '${set.reps} reps',
        ExerciseTrackingMode.weightedReps =>
          '${fmtKg(set.weightKg)} kg × ${set.reps}',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final rir = effectiveRir(set.rir, set.rpe);

    return AnimatedSize(
      duration: const Duration(milliseconds: 150),
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(AppRadius.small),
            highlightColor: c.pressedOverlay,
            splashColor: c.pressedOverlay,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${set.setNumber}',
                      style: t.meta.copyWith(
                        color: isPressed ? c.accent : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: _result, style: t.body),
                          if (rir != null)
                            TextSpan(
                              text: '  ·  RIR ${fmtRir(rir)}',
                              style: t.meta,
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isPr) const StatusBadge.pr(),
                ],
              ),
            ),
          ),
          if (isPressed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Row(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: 'Edit',
                      icon: Icons.edit_outlined,
                      onPressed: onEdit,
                    ),
                  ),
                  Expanded(
                    child: SecondaryButton.destructive(
                      label: 'Delete',
                      icon: Icons.delete_outline_rounded,
                      onPressed: onDelete,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Edit set sheet ───────────────────────────────────────────────────────────

class _EditSetSheet extends ConsumerStatefulWidget {
  final WorkoutSet set;
  final String exerciseName;
  final ExerciseTrackingMode mode;
  final VoidCallback onSaved;
  final Future<void> Function(double weightKg, int reps, double? oldWeightKg)
      onPersonalRecord;
  const _EditSetSheet({
    required this.set,
    required this.exerciseName,
    required this.mode,
    required this.onSaved,
    required this.onPersonalRecord,
  });

  @override
  ConsumerState<_EditSetSheet> createState() => _EditSetSheetState();
}

class _EditSetSheetState extends ConsumerState<_EditSetSheet> {
  late double _weight;
  late int _reps;
  late int _durationSeconds;
  // [_rir] always holds a valid 0..5 value; [_rirSet] tracks whether the
  // user has actually recorded an RIR (distinguishes "not recorded" from
  // the legitimate RIR value 0 = failure).
  late double _rir;
  late bool _rirSet;
  late TextEditingController _notesCtrl;
  bool _saving = false;

  bool get _isTimed => widget.mode == ExerciseTrackingMode.timed;

  @override
  void initState() {
    super.initState();
    _weight = widget.set.weightKg;
    _reps = widget.set.reps;
    _durationSeconds = widget.set.durationSeconds ?? 0;
    final initialRir = effectiveRir(widget.set.rir, widget.set.rpe);
    _rir = initialRir ?? 2.0;
    _rirSet = initialRir != null;
    _notesCtrl = TextEditingController(text: widget.set.notes ?? '');
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final db = ref.read(databaseProvider);
    final changedWeightOrReps = !_isTimed &&
        (!sameRecordWeight(_weight, widget.set.weightKg) ||
            _reps != widget.set.reps);
    final oldPrKg = changedWeightOrReps
        ? await db.setsDao.getPersonalRecord(widget.set.exerciseId)
        : null;
    final oldBestReps = oldPrKg != null && oldPrKg > 0
        ? await db.setsDao.getBestRepsAtWeight(widget.set.exerciseId, oldPrKg)
        : 0;
    final prResult = changedWeightOrReps
        ? evaluateWeightPersonalRecord(
            currentTopWeightKg: oldPrKg,
            bestRepsAtCurrentTopWeight: oldBestReps,
            weightKg: _weight,
            reps: _reps,
          )
        : PersonalRecordAttemptResult.none;

    await db.setsDao.updateSet(WorkoutSetsCompanion(
          id: Value(widget.set.id),
          sessionId: Value(widget.set.sessionId),
          exerciseId: Value(widget.set.exerciseId),
          setNumber: Value(widget.set.setNumber),
          reps: Value(_reps),
          weightKg: Value(_weight),
          durationSeconds:
              Value(_isTimed ? _durationSeconds : widget.set.durationSeconds),
          // Dual-write for one release: rir is the source of truth, rpe is
          // derived so legacy code paths/exports still see a valid value.
          rir: Value(_rirSet ? _rir : null),
          rpe: Value(_rirSet ? rpeFromRir(_rir) : null),
          notes: Value(_notesCtrl.text.trim().isEmpty
              ? null
              : _notesCtrl.text.trim()),
        ));
    widget.onSaved();
    if (mounted) Navigator.of(context).pop();
    if (prResult.isPersonalRecord) {
      await widget.onPersonalRecord(_weight, _reps, oldPrKg);
    }
  }

  /// A `meta` label above a field, as in the workout's edit-set sheet.
  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(left: AppSpace.xs, bottom: AppSpace.xs),
        child: Text(text, style: context.type.meta),
      );

  @override
  Widget build(BuildContext context) {
    final showWeight = widget.mode == ExerciseTrackingMode.weightedReps;
    final saveEnabled = switch (widget.mode) {
      ExerciseTrackingMode.timed => _durationSeconds > 0,
      ExerciseTrackingMode.bodyweightReps => _reps > 0,
      ExerciseTrackingMode.weightedReps => _weight > 0 && _reps > 0,
    };

    final weightField = ValueField(
      value: fmtKg(_weight),
      unit: 'kg',
      semanticLabel: 'Weight',
      onDecrement: () =>
          setState(() => _weight = (_weight - 0.5).clamp(0.0, 9999.0)),
      onIncrement: () =>
          setState(() => _weight = (_weight + 0.5).clamp(0.0, 9999.0)),
    );
    final repsField = ValueField(
      value: '$_reps',
      unit: 'reps',
      semanticLabel: 'Reps',
      onDecrement: () => setState(() => _reps = (_reps - 1).clamp(0, 9999)),
      onIncrement: () => setState(() => _reps = (_reps + 1).clamp(0, 9999)),
    );
    final durationField = ValueField(
      value: fmtSeconds(_durationSeconds),
      semanticLabel: 'Duration',
      onDecrement: () => setState(() =>
          _durationSeconds = (_durationSeconds - 5).clamp(0, 99999)),
      onIncrement: () => setState(() =>
          _durationSeconds = (_durationSeconds + 5).clamp(0, 99999)),
    );

    return AppSheet(
      title: 'Edit set ${widget.set.setNumber}',
      subtitle: widget.exerciseName,
      trailing: TextAction(
        label: 'Cancel',
        onPressed: () => Navigator.pop(context),
      ),
      primary: PrimaryButton(
        label: 'Save',
        onPressed: (saveEnabled && !_saving) ? _save : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isTimed) ...[
            _label('Duration'),
            durationField,
          ] else if (showWeight)
            Row(
              spacing: AppSpace.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_label('Weight'), weightField],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_label('Reps'), repsField],
                  ),
                ),
              ],
            )
          else ...[
            _label('Reps'),
            repsField,
          ],
          const SizedBox(height: AppSpace.lg),
          _label('RIR · lower is harder'),
          RirGrid(
            selected: _rirSet ? _rir : null,
            hasSelection: true,
            onSelected: (v) => setState(() {
              if (v == null) {
                _rirSet = false;
              } else {
                _rir = v;
                _rirSet = true;
              }
            }),
          ),
          const SizedBox(height: AppSpace.lg),
          _label('Notes'),
          TextField(
            controller: _notesCtrl,
            maxLines: 4,
            minLines: 1,
            style: context.type.body,
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

String _formatDate(DateTime d) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${days[d.weekday - 1]}, ${fmtDate(d)}';
}
