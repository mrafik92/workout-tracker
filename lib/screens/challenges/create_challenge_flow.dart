import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../models/exercise_muscle_seed.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/challenges_providers.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../utils/constants.dart';
import '../../utils/exercise_deduplicator.dart';
import '../../widgets/ui/ui.dart';
import '../settings/widgets/muscle_assignment_sheet.dart';

/// "New challenge": pick an exercise (or create one), then set its goal.
/// Each step is a sheet with one white button.
Future<void> showCreateChallengeFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final exercises = (await ref.read(
    exercisesProvider.future,
  )).where((e) => !e.archived).toList();
  if (!context.mounted) return;

  final picked = await showAppSheet<Exercise>(
    context,
    builder: (ctx) => _ChallengeExercisePickerSheet(
      exercises: exercises,
      onCreateNew: (name, muscles, mode) async {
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
        final all = await db.exercisesDao.getAllExercises();
        return all.where((e) => e.id == id).firstOrNull;
      },
    ),
  );

  if (picked == null || !context.mounted) return;
  await _promptTargetAndSave(context, ref, picked);
}

Future<void> _promptTargetAndSave(
  BuildContext context,
  WidgetRef ref,
  Exercise exercise,
) async {
  final mode = exercise.mode;
  final durCtrl = TextEditingController(text: '90');
  final repsCtrl = TextEditingController(
    text: mode == ExerciseTrackingMode.bodyweightReps ? '20' : '5',
  );
  final weightCtrl = TextEditingController(text: '100');

  final ok = await showAppSheet<bool>(
    context,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final t = ctx.type;

        Widget field(
          TextEditingController ctrl,
          String suffix, {
          bool autofocus = false,
          bool decimal = false,
        }) => TextField(
          controller: ctrl,
          autofocus: autofocus,
          style: t.body,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          decoration: InputDecoration(suffixText: suffix),
          onChanged: (_) => setSheet(() {}),
        );

        /// Quick picks under the field; the one matching the field is on.
        Widget presets(
          TextEditingController ctrl,
          List<int> values,
          String Function(int) label,
        ) => Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final v in values)
              Choice(
                label: label(v),
                selected: ctrl.text.trim() == '$v',
                onSelected: (_) => setSheet(() => ctrl.text = '$v'),
              ),
          ],
        );

        return AppSheet(
          title: 'Set a goal',
          subtitle: '${exercise.name} · ${mode.shortLabel}',
          primary: PrimaryButton(
            label: 'Create challenge',
            onPressed: () => Navigator.pop(ctx, true),
          ),
          child: switch (mode) {
            ExerciseTrackingMode.timed => LabeledField(
              label: 'Target time',
              hint: 'seconds',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.sm,
                children: [
                  field(durCtrl, 's', autofocus: true),
                  presets(durCtrl, const [60, 90, 120, 180], fmtChallengeSec),
                ],
              ),
            ),
            ExerciseTrackingMode.bodyweightReps => LabeledField(
              label: 'Target reps',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.sm,
                children: [
                  field(repsCtrl, 'reps', autofocus: true),
                  presets(repsCtrl, const [10, 15, 20, 30, 50], (r) => '$r'),
                ],
              ),
            ),
            ExerciseTrackingMode.weightedReps => Row(
              spacing: AppSpace.md,
              children: [
                Expanded(
                  child: LabeledField(
                    label: 'Target weight',
                    child: field(
                      weightCtrl,
                      'kg',
                      autofocus: true,
                      decimal: true,
                    ),
                  ),
                ),
                Expanded(
                  child: LabeledField(
                    label: 'Target reps',
                    child: field(repsCtrl, 'reps'),
                  ),
                ),
              ],
            ),
          },
        );
      },
    ),
  );

  if (ok != true) return;
  final db = ref.read(databaseProvider);
  await db.challengesDao.insertChallenge(
    ChallengesCompanion.insert(
      exerciseId: exercise.id,
      targetDurationSeconds: mode == ExerciseTrackingMode.timed
          ? Value((int.tryParse(durCtrl.text.trim()) ?? 90).clamp(5, 7200))
          : const Value.absent(),
      targetReps: mode != ExerciseTrackingMode.timed
          ? Value((int.tryParse(repsCtrl.text.trim()) ?? 10).clamp(1, 500))
          : const Value.absent(),
      targetWeightKg: mode == ExerciseTrackingMode.weightedReps
          ? Value(
              (double.tryParse(weightCtrl.text.replaceAll(',', '.')) ?? 60)
                  .clamp(0.5, 1000),
            )
          : const Value.absent(),
    ),
  );
  ref.invalidate(activeChallengesProvider);
}

/// Step 1: search the library or type a new name. Pops the chosen (or
/// newly created) [Exercise].
class _ChallengeExercisePickerSheet extends StatefulWidget {
  final List<Exercise> exercises;
  final Future<Exercise?> Function(
    String name,
    List<ExerciseMuscleSeed> muscles,
    ExerciseTrackingMode mode,
  )
  onCreateNew;

  const _ChallengeExercisePickerSheet({
    required this.exercises,
    required this.onCreateNew,
  });

  @override
  State<_ChallengeExercisePickerSheet> createState() =>
      _ChallengeExercisePickerSheetState();
}

class _ChallengeExercisePickerSheetState
    extends State<_ChallengeExercisePickerSheet> {
  String _query = '';

  List<Exercise> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.exercises;
    final starts = widget.exercises
        .where((e) => e.name.toLowerCase().startsWith(q))
        .toList();
    final contains = widget.exercises
        .where(
          (e) =>
              !e.name.toLowerCase().startsWith(q) &&
              matchesExerciseSearch(e.name, q),
        )
        .toList();
    return [...starts, ...contains];
  }

  /// Step 1b: a new exercise needs its muscles and tracking mode.
  Future<void> _promptCreateNew(BuildContext sheetCtx) async {
    List<ExerciseMuscleSeed> assignments = [];
    ExerciseTrackingMode trackingMode = ExerciseTrackingMode.bodyweightReps;
    final name = _query.trim();

    final confirmed = await showAppSheet<bool>(
      sheetCtx,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final t = ctx.type;
          final primarySeed = assignments
              .where((a) => a.role == ExerciseMuscleRole.primary)
              .firstOrNull;
          final secondarySeeds = assignments
              .where((a) => a.role == ExerciseMuscleRole.secondary)
              .toList();
          return AppSheet(
            title: 'Add "$name"',
            subtitle: 'A new exercise for your library',
            primary: PrimaryButton(
              label: 'Create and add',
              onPressed: primarySeed == null
                  ? null
                  : () => Navigator.pop(ctx, true),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.lg,
              children: [
                LabeledField(
                  label: 'Muscles worked',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.sm,
                    children: [
                      Text(
                        primarySeed == null
                            ? 'Pick one primary muscle (required) and any '
                                  'secondary ones.'
                            : [
                                '${primarySeed.muscle} (primary)',
                                for (final s in secondarySeeds) s.muscle,
                              ].join(' · '),
                        style: primarySeed == null ? t.meta : t.body,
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
                            setSheet(() => assignments = result);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                LabeledField(
                  label: 'Tracking mode',
                  child: Row(
                    spacing: AppSpace.sm,
                    children: [
                      for (final m in const [
                        ExerciseTrackingMode.weightedReps,
                        ExerciseTrackingMode.bodyweightReps,
                        ExerciseTrackingMode.timed,
                      ])
                        Expanded(
                          child: Choice(
                            label: m.shortLabel,
                            fill: true,
                            selected: trackingMode == m,
                            onSelected: (_) => setSheet(() => trackingMode = m),
                          ),
                        ),
                    ],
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

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final list = _filtered;
    final query = _query.trim();
    final showCreate =
        query.isNotEmpty &&
        !widget.exercises.any(
          (e) => e.name.toLowerCase() == query.toLowerCase(),
        );

    return AppSheet(
      title: 'New challenge',
      subtitle: 'Choose an exercise',
      scrollableChild: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            style: t.body,
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Search or type a new one (Dead hang, Pull-ups)',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          if (showCreate)
            ListRow(
              icon: Icons.add_rounded,
              iconActive: true,
              title: 'Create "$query"',
              subtitle: 'Set its muscles and tracking mode',
              onTap: () => _promptCreateNew(context),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: AppSpace.lg),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final ex = list[i];
                return ListRow(
                  title: ex.name,
                  subtitle: ex.mode.shortLabel,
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
