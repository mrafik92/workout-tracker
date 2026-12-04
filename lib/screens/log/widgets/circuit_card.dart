import 'package:flutter/material.dart';
import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../models/next_wod_result.dart';
import '../../../models/weight_suggestion.dart';
import '../../../models/wod_item.dart';
import '../models/session_models.dart';
import '../session_formatters.dart';
import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';
import 'session_common.dart';
import 'history_chip_row.dart';
import 'set_row.dart';
import 'check_circle_button.dart';

/// One round of a circuit exercise: the same row as a standalone set
/// ([SetRowItem]), numbered by round. The current round is editable and
/// ends in [doneControl]; logged rounds hand taps to [onEdit].
class RoundRowItem extends StatelessWidget {
  final int roundIndex;
  final bool isTimed;
  final ExerciseTrackingMode trackingMode;
  final bool isActive;
  final bool isDone;
  final SetData data;
  final WeightSuggestion? suggestion;
  final void Function(SetData)? onChanged;
  final VoidCallback? onEdit;
  final Widget? doneControl;

  const RoundRowItem({super.key, 
    required this.roundIndex,
    this.isTimed = false,
    ExerciseTrackingMode? trackingMode,
    required this.isActive, required this.isDone,
    required this.data,
    this.suggestion,
    required this.onChanged, this.onEdit,
    this.doneControl,
  }) : trackingMode = trackingMode ??
            (isTimed
                ? ExerciseTrackingMode.timed
                : ExerciseTrackingMode.weightedReps);

  @override
  Widget build(BuildContext context) {
    return SetRowItem(
      key: onEdit != null ? ValueKey('round-edit-$roundIndex') : null,
      setIndex: roundIndex,
      trackingMode: trackingMode,
      isActive: isActive,
      isDone: isDone,
      isSkipped: false,
      canSkip: false,
      data: data,
      suggestion: suggestion,
      onChanged: onChanged,
      onSkip: () {},
      onEdit: onEdit,
      doneControl: doneControl,
      inputKey: ValueKey('round-input-$roundIndex'),
    );
  }
}

class CircuitExerciseSection extends StatelessWidget {
  final WodExerciseEntry exercise;
  final int rounds;
  final bool isCurrentExercise;
  final int currentRound;
  final List<SetData> setData;
  final List<WorkoutSet> lastSets;
  final double? prKg;
  final int? prDurationSeconds;
  final List<ExerciseHistory> historyTabs;
  final bool historyExpanded;
  final VoidCallback onToggleHistory;
  final void Function(int, SetData) onSetDataChanged;
  final VoidCallback? onDoneSet;
  final VoidCallback? onStartTimer;
  final VoidCallback? onStopTimer;
  final VoidCallback onShowActions;
  final void Function(int round)? onEditRound;
  final bool timedRunning;
  final int timedElapsed;
  final bool timedStopped;

  const CircuitExerciseSection({super.key, 
    required this.exercise, required this.rounds,
    required this.isCurrentExercise, required this.currentRound,
    required this.setData, required this.lastSets,
    required this.prKg, required this.prDurationSeconds,
    this.historyTabs = const [],
    required this.historyExpanded, required this.onToggleHistory,
    required this.onSetDataChanged, required this.onDoneSet,
    required this.onStartTimer, required this.onStopTimer,
    required this.onShowActions, this.onEditRound,
    required this.timedRunning, required this.timedElapsed, required this.timedStopped,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final te = exercise.templateExercise;
    final mode = exercise.exercise.mode;
    final isTimed = exercise.exercise.isTimedMode;
    final rir = effectiveRir(te.targetRir, te.targetRpe);
    final target = [
      isTimed ? fmtSec(te.repRangeMin) : '${te.repRangeMax} reps',
      if (rir != null) 'target RIR ${fmtRir(rir)}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
              exercise.exercise.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconAction.bare(
            icon: Icons.more_horiz,
            tooltip: 'Exercise actions',
            onPressed: onShowActions,
          ),
        ]),
        Text(target, style: t.meta),
        HistoryChipRow(
          lastSets: lastSets,
          isTimed: isTimed,
          trackingMode: mode,
          prKg: prKg, prDurationSeconds: prDurationSeconds,
          expanded: historyExpanded, onToggle: onToggleHistory,
          tabs: historyTabs,
        ),
        const SizedBox(height: AppSpace.xs),
        for (int r = 0; r < rounds; r++)
          Builder(builder: (context) {
            final isRoundActive = isCurrentExercise && r == currentRound;
            final isRoundDone = r < currentRound || (!isCurrentExercise && r < setData.length &&
                (isTimed ? setData[r].durationSeconds > 0 : setData[r].reps > 0));
            return KeyedSubtree(
              key: ValueKey('round-row-$r'),
              child: RoundRowItem(
                roundIndex: r,
                isTimed: isTimed,
                trackingMode: mode,
                isActive: isRoundActive,
                isDone: isRoundDone,
                data: r < setData.length ? setData[r] : SetData(weightKg: 0, reps: 0),
                suggestion: exercise.suggestion,
                onChanged: isRoundActive ? (d) => onSetDataChanged(r, d) : null,
                onEdit: (isRoundDone && !isRoundActive && onEditRound != null)
                    ? () => onEditRound!(r)
                    : null,
                doneControl: isRoundActive && onDoneSet != null && !isTimed
                    ? CheckCircleButton(
                        key: ValueKey('circ-check-${te.exerciseId}-$currentRound'),
                        semanticLabel: 'Round ${r + 1} done',
                        onDone: onDoneSet!,
                      )
                    : null,
              ),
            );
          }),
        if (isCurrentExercise && suggestionText(exercise.suggestion) != null) ...[
          const SizedBox(height: AppSpace.sm),
          SuggestionLine(suggestion: exercise.suggestion),
        ],
        if (isCurrentExercise && onDoneSet != null && isTimed) ...[
          const SizedBox(height: AppSpace.md),
          TimedSetInput(
            running: timedRunning, elapsed: timedElapsed, stopped: timedStopped,
            target: te.repRangeMin, isCircuit: true,
            onStart: onStartTimer ?? () {}, onStop: onStopTimer ?? () {},
          ),
        ],
      ]),
    );
  }
}

/// A circuit: one flat [AppCard] with the circuit's name and rounds as its
/// header, then each exercise as a [CircuitExerciseSection] (same anatomy and
/// rows as an [ExerciseCard]) separated by hairlines.
class CircuitCard extends StatelessWidget {
  final WodCircuit circuit;
  final CardState cardState;
  final int itemIndex;
  final int currentItemIdx;
  final int currentSetIdx;
  final int currentCircuitExIdx;
  /// Logged values keyed by template-exercise id (one list per slot).
  final Map<int, List<SetData>> setData;
  final Map<int, List<WorkoutSet>> lastSets;
  final Map<int, double?> prData;
  final Map<int, int?> prDurationData;
  final Map<int, List<ExerciseHistory>> historyTabsByExerciseId;
  final Map<int, bool> historyExpanded;
  final void Function(int) onToggleHistory;
  /// (template-exercise id, round, value).
  final void Function(int, int, SetData) onSetDataChanged;
  final VoidCallback? onDoneSet;
  final VoidCallback? onStartTimer;
  final VoidCallback? onStopTimer;
  final VoidCallback onShowCircuitActions;
  final void Function(int) onShowExerciseActions;
  final void Function(int exIdx, int round)? onEditRound;
  final bool timedRunning;
  final int timedElapsed;
  final bool timedStopped;
  final int? dragIndex;

  const CircuitCard({super.key, 
    required this.circuit, required this.cardState, required this.itemIndex,
    required this.currentItemIdx, required this.currentSetIdx,
    required this.currentCircuitExIdx, required this.setData, required this.lastSets,
    required this.prData, required this.prDurationData,
    this.historyTabsByExerciseId = const {},
    required this.historyExpanded,
    required this.onToggleHistory, required this.onSetDataChanged,
    required this.onDoneSet, required this.onStartTimer, required this.onStopTimer,
    required this.onShowCircuitActions, required this.onShowExerciseActions,
    this.onEditRound,
    required this.timedRunning, required this.timedElapsed, required this.timedStopped,
    this.dragIndex,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final isActive = cardState == CardState.active && itemIndex == currentItemIdx;
    final isDone = cardState == CardState.completed;
    final name = circuit.name != null && circuit.name!.isNotEmpty ? circuit.name! : 'Circuit';
    final rest = circuit.restBetweenRoundsSeconds;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpace.card, AppSpace.card, AppSpace.card, AppSpace.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Circuit header
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.headline.copyWith(color: isDone ? c.textMuted : c.text),
            ),
            Text(
              [
                'Circuit',
                '${circuit.rounds} ${circuit.rounds == 1 ? 'round' : 'rounds'}',
                if (rest > 0) '${rest}s rest between rounds',
              ].join(' · '),
              style: t.meta,
            ),
          ])),
          if (dragIndex != null)
            ReorderableDragStartListener(
              index: dragIndex!,
              child: Semantics(
                label: 'Reorder',
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(Icons.drag_indicator_rounded, size: 20, color: c.textMuted),
                ),
              ),
            ),
          IconAction.bare(
            icon: Icons.more_horiz,
            tooltip: 'Circuit actions',
            onPressed: onShowCircuitActions,
          ),
        ]),
        for (int exIdx = 0; exIdx < circuit.exercises.length; exIdx++) ...[
          const Divider(height: AppSpace.lg),
          CircuitExerciseSection(
            exercise: circuit.exercises[exIdx],
            rounds: circuit.rounds,
            isCurrentExercise: isActive && exIdx == currentCircuitExIdx,
            currentRound: isActive ? currentSetIdx : -1,
            setData: setData[circuit.exercises[exIdx].templateExercise.id] ?? [],
            lastSets: lastSets[circuit.exercises[exIdx].templateExercise.exerciseId] ?? [],
            prKg: prData[circuit.exercises[exIdx].templateExercise.exerciseId],
            prDurationSeconds: prDurationData[circuit.exercises[exIdx].templateExercise.exerciseId],
            historyTabs: historyTabsByExerciseId[circuit.exercises[exIdx].templateExercise.exerciseId] ?? const [],
            historyExpanded: historyExpanded[circuit.exercises[exIdx].templateExercise.exerciseId] ?? false,
            onToggleHistory: () => onToggleHistory(circuit.exercises[exIdx].templateExercise.exerciseId),
            onSetDataChanged: (r, d) => onSetDataChanged(circuit.exercises[exIdx].templateExercise.id, r, d),
            onDoneSet: isActive && exIdx == currentCircuitExIdx ? onDoneSet : null,
            onStartTimer: isActive && exIdx == currentCircuitExIdx ? onStartTimer : null,
            onStopTimer: isActive && exIdx == currentCircuitExIdx ? onStopTimer : null,
            onShowActions: () => onShowExerciseActions(exIdx),
            onEditRound: onEditRound == null
                ? null
                : (round) => onEditRound!(exIdx, round),
            timedRunning: isActive && exIdx == currentCircuitExIdx ? timedRunning : false,
            timedElapsed: isActive && exIdx == currentCircuitExIdx ? timedElapsed : 0,
            timedStopped: isActive && exIdx == currentCircuitExIdx ? timedStopped : false,
          ),
        ],
      ]),
    );
  }
}
