import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/next_wod_result.dart';
import '../../models/weight_suggestion.dart';
import '../../models/wod_item.dart';
import '../../providers/next_workout_provider.dart';
import '../../widgets/session_route.dart';
import '../../widgets/ui/ui.dart';
import '../log/active_session_screen.dart';
import '../settings/widgets/program_widgets.dart';
import '../../services/workout_progress_store.dart';

String _lastDoneLabel(DateTime? date) {
  if (date == null) return 'Never done';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(date.year, date.month, date.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return 'Done today';
  if (diff == 1) return 'Done yesterday';
  return 'Done ${diff}d ago';
}

class WeekWodsScreen extends ConsumerStatefulWidget {
  const WeekWodsScreen({super.key});

  @override
  ConsumerState<WeekWodsScreen> createState() => _WeekWodsScreenState();
}

class _WeekWodsScreenState extends ConsumerState<WeekWodsScreen> {
  int? _selectedWodId;
  final Map<int, bool> _hasProgress = {};

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final wods = await ref.read(allCurrentPhaseWodsProvider.future);
    final has = {
      for (final r in wods)
        r.wodTemplate.id: await WorkoutProgressStore.has(r.wodTemplate.id),
    };
    if (!mounted) return;
    setState(() => _hasProgress.addAll(has));
  }

  Future<void> _startWod(
    NextWodResult result, {
    bool resume = false,
    Rect? origin,
  }) async {
    unawaited(HapticFeedback.mediumImpact());
    await Navigator.of(context).push(
      sessionRoute(
        ActiveSessionScreen(result: result, autoResume: resume),
        origin: origin,
      ),
    );
    await _loadProgress();
  }

  Future<void> _discardProgress(int wodId) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Discard progress?',
      message: 'Your saved progress for this workout will be lost.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await WorkoutProgressStore.clear(wodId);
    if (!mounted) return;
    setState(() => _hasProgress[wodId] = false);
  }

  /// The screen around [body]: header, and an optional pinned [bottom].
  Widget _frame({
    required String title,
    String? meta,
    required Widget body,
    Widget? bottom,
  }) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(title: title, meta: meta),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: body,
            ),
          ),
          if (bottom != null)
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
                  child: bottom,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allWodsAsync = ref.watch(allCurrentPhaseWodsProvider);
    final recommendedAsync = ref.watch(nextWodProvider);
    final recommendedId = recommendedAsync.valueOrNull?.wodTemplate.id;

    return allWodsAsync.when(
      loading: () => _frame(
        title: 'This week',
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => _frame(
        title: 'This week',
        body: Center(child: Text('Error: $e', style: context.type.meta)),
      ),
      data: (wods) {
        if (wods.isEmpty) {
          return _frame(
            title: 'This week',
            body: const Center(
              child: EmptyState(
                icon: Icons.fitness_center_rounded,
                title: 'No workouts configured.',
              ),
            ),
          );
        }

        final selectedId =
            _selectedWodId ?? recommendedId ?? wods.first.wodTemplate.id;
        final selected = wods.firstWhere(
          (r) => r.wodTemplate.id == selectedId,
          orElse: () => wods.first,
        );
        final selectedHasProgress = _hasProgress[selectedId] ?? false;
        final rec = wods.first; // for header title

        final Widget bottom = selectedHasProgress
            ? Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (button) => PrimaryButton(
                        label: 'Resume ${selected.wodTemplate.name}',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => _startWod(
                          selected,
                          resume: true,
                          origin: globalRectOf(button),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  IconAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Discard progress',
                    onPressed: () => _discardProgress(selectedId),
                  ),
                ],
              )
            : Builder(
                builder: (button) => PrimaryButton(
                  label: 'Start ${selected.wodTemplate.name}',
                  icon: selected.wodTemplate.id == recommendedId
                      ? Icons.fitness_center_rounded
                      : Icons.shuffle_rounded,
                  onPressed: () =>
                      _startWod(selected, origin: globalRectOf(button)),
                ),
              );

        return _frame(
          title: rec.program?.name ?? 'Workout',
          meta:
              'Week ${rec.weekNumberInProgram ?? 1} of '
              '${rec.totalProgramWeeks ?? 1}',
          bottom: bottom,
          body: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.xs,
              AppSpace.gutter,
              AppSpace.xl,
            ),
            itemCount: wods.length,
            itemBuilder: (_, i) {
              final r = wods[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                child: _WodTile(
                  result: r,
                  isRecommended: r.wodTemplate.id == recommendedId,
                  isSelected: r.wodTemplate.id == selectedId,
                  hasProgress: _hasProgress[r.wodTemplate.id] ?? false,
                  onTap: () =>
                      setState(() => _selectedWodId = r.wodTemplate.id),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ─── WOD Tile ──────────────────────────────────────────────────────────────────

/// One workout of the week: name, "4 exercises · Done 7d ago", and "Next"
/// in `text` weight on the recommended one. The selected card opens to its
/// exercises, each with its prescription and the coaching suggestion.
class _WodTile extends StatelessWidget {
  final NextWodResult result;
  final bool isRecommended;
  final bool isSelected;
  final bool hasProgress;
  final VoidCallback onTap;

  const _WodTile({
    required this.result,
    required this.isRecommended,
    required this.isSelected,
    required this.hasProgress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final count = result.allExercises.length;
    final meta = [
      if (hasProgress) 'In progress',
      '$count exercise${count == 1 ? '' : 's'}',
      _lastDoneLabel(result.lastSessionDate),
    ].join(' · ');
    final items = result.items;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(result.wodTemplate.name, style: t.headline),
                    const SizedBox(height: 2),
                    Text(meta, style: t.meta),
                  ],
                ),
              ),
              if (isRecommended) ...[
                const SizedBox(width: AppSpace.sm),
                Text(
                  'Next',
                  style: t.meta.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(width: AppSpace.xs),
              AnimatedRotation(
                turns: isSelected ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: c.textFaint,
                ),
              ),
            ],
          ),
          // ── Item list (expanded) ──────────────────────────────────
          if (isSelected && items.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpace.sm),
            for (final (i, item) in items.indexed)
              switch (item) {
                StandaloneWodExercise(:final entry) => _ExerciseRow(
                  entry: entry,
                ),
                WodCircuit() => _CircuitBlock(
                  circuit: item,
                  first: i == 0,
                  last: i == items.length - 1,
                ),
              },
          ],
        ],
      ),
    );
  }
}

// ── Exercise row ───────────────────────────────────────────────────────────────

class _ExerciseRow extends StatelessWidget {
  final WodExerciseEntry entry;
  final bool inCircuit;
  const _ExerciseRow({required this.entry, this.inCircuit = false});

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.exercise.name, style: t.body),
                Text(
                  prescriptionLine(
                    entry.templateExercise,
                    entry.exercise,
                    sets: !inCircuit,
                    rest: false,
                  ),
                  style: t.meta,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          _Suggestion(suggestion: entry.suggestion),
        ],
      ),
    );
  }
}

// ── Circuit block ──────────────────────────────────────────────────────────────

/// A circuit inside a workout card: an in-card [GroupLabel] with its rounds
/// and rest, set apart by hairlines, over its exercises.
class _CircuitBlock extends StatelessWidget {
  final WodCircuit circuit;
  final bool first;
  final bool last;
  const _CircuitBlock({
    required this.circuit,
    required this.first,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    final rest = circuit.restBetweenRoundsSeconds;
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
            circuitName(circuit.name),
            trailing: Text(
              '${circuit.rounds} rounds'
              '${rest > 0 ? ' · ${formatSeconds(rest)} rest' : ''}',
              style: context.type.meta,
            ),
          ),
          for (final e in circuit.exercises)
            _ExerciseRow(entry: e, inCircuit: true),
          if (!last) const Divider(height: AppSpace.md),
        ],
      ),
    );
  }
}

// ── Suggestion ─────────────────────────────────────────────────────────────────

/// The coaching suggestion for the next session, right-aligned: the target
/// in `accent` (data) over what changed in `meta` ("Weight up", "Hold").
class _Suggestion extends StatelessWidget {
  final WeightSuggestion suggestion;
  const _Suggestion({required this.suggestion});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    if (suggestion.type == SuggestionType.noHistory) {
      return Text('—', style: t.meta);
    }

    final isTimed = suggestion.suggestedDurationSeconds != null;
    final change = switch (suggestion.type) {
      SuggestionType.increase => isTimed ? 'Time up' : 'Weight up',
      SuggestionType.increaseReps => 'Reps up',
      SuggestionType.maintain || SuggestionType.noHistory => 'Hold',
      SuggestionType.decrease => isTimed ? 'Time down' : 'Weight down',
    };

    final String target;
    if (isTimed) {
      target = formatSeconds(suggestion.suggestedDurationSeconds!);
    } else if (suggestion.suggestedReps != null) {
      target = '× ${suggestion.suggestedReps}';
    } else if (suggestion.suggestedKg != null) {
      target = '${suggestion.suggestedKg!.toStringAsFixed(1)} kg';
    } else {
      target = '—';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          target,
          style: t.body.copyWith(color: c.accent, fontWeight: FontWeight.w600),
        ),
        Text(change, style: t.meta),
      ],
    );
  }
}
