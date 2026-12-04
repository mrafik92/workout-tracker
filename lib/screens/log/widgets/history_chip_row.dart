import 'package:flutter/material.dart';
import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';
import '../models/session_models.dart';
import '../session_formatters.dart';

/// The personal record shown on an exercise's "Last" line: "77.5 kg",
/// "12 reps" (bodyweight: best reps of the last session) or "0:45" (timed).
/// Null when there is none.
String? personalRecordLabel({
  required ExerciseTrackingMode trackingMode,
  required double? prKg,
  required int? prDurationSeconds,
  required List<WorkoutSet> lastSets,
}) {
  switch (trackingMode) {
    case ExerciseTrackingMode.timed:
      return (prDurationSeconds != null && prDurationSeconds > 0)
          ? fmtSec(prDurationSeconds)
          : null;
    case ExerciseTrackingMode.bodyweightReps:
      final bestReps = lastSets.fold<int>(0, (m, s) => s.reps > m ? s.reps : m);
      return bestReps > 0 ? '$bestReps reps' : null;
    case ExerciseTrackingMode.weightedReps:
      return (prKg != null && prKg > 0) ? '${fmtW(prKg)} kg' : null;
  }
}

/// One line summary of a logged session: "77.5 kg × 8, 7, 6",
/// "80 kg × 6, 82.5 kg × 5", "12, 10, 9 reps" or "0:30, 0:35".
String summarizeSets(List<WorkoutSet> sets, ExerciseTrackingMode mode) {
  if (sets.isEmpty) return '';
  switch (mode) {
    case ExerciseTrackingMode.timed:
      return sets.map((s) => fmtSec(s.durationSeconds ?? 0)).join(', ');
    case ExerciseTrackingMode.bodyweightReps:
      return '${sets.map((s) => s.reps).join(', ')} reps';
    case ExerciseTrackingMode.weightedReps:
      final sameWeight = sets.every((s) => s.weightKg == sets.first.weightKg);
      if (sameWeight) {
        return '${fmtW(sets.first.weightKg)} kg × ${sets.map((s) => s.reps).join(', ')}';
      }
      return sets.map((s) => '${fmtW(s.weightKg)} kg × ${s.reps}').join(', ');
  }
}

/// The "Last: … · PR …" meta line of an exercise card. Tapping it expands the
/// previous session's sets in an inset under it. When the exercise has
/// linked variations ([tabs]) the inset switches between their logs, and
/// says which one was done last.
class HistoryChipRow extends StatefulWidget {
  final List<WorkoutSet> lastSets;
  final bool isTimed;
  final ExerciseTrackingMode trackingMode;

  /// The record, appended to the line as "PR 77.5 kg" (see
  /// [personalRecordLabel]).
  final double? prKg;
  final int? prDurationSeconds;
  final bool expanded;
  final VoidCallback onToggle;

  /// Optional named histories (e.g. the card's exercise + its most recently
  /// performed variation). When any has sets, they replace [lastSets] in the
  /// panel; with two, a switch lets the user flip between them.
  final List<ExerciseHistory> tabs;

  const HistoryChipRow({super.key,
    required this.lastSets,
    this.isTimed = false,
    ExerciseTrackingMode? trackingMode,
    required this.prKg, required this.prDurationSeconds,
    required this.expanded, required this.onToggle,
    this.tabs = const [],
  }) : trackingMode = trackingMode ??
            (isTimed
                ? ExerciseTrackingMode.timed
                : ExerciseTrackingMode.weightedReps);

  @override
  State<HistoryChipRow> createState() => _HistoryChipRowState();
}

class _HistoryChipRowState extends State<HistoryChipRow> {
  int _tab = 0;

  List<ExerciseHistory> get _tabs =>
      widget.tabs.where((t) => t.sets.isNotEmpty).toList();

  @override
  void didUpdateWidget(covariant HistoryChipRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldNames = oldWidget.tabs.map((t) => t.name).join('|');
    final newNames = widget.tabs.map((t) => t.name).join('|');
    if (oldNames != newNames) {
      _tab = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final tabs = _tabs;
    final hasHistory = tabs.isNotEmpty || widget.lastSets.isNotEmpty;
    final pr = personalRecordLabel(
      trackingMode: widget.trackingMode,
      prKg: widget.prKg,
      prDurationSeconds: widget.prDurationSeconds,
      lastSets: widget.lastSets,
    );
    if (!hasHistory) {
      return pr == null ? const SizedBox.shrink() : Text('PR $pr', style: t.meta);
    }

    final lastWasVariation =
        tabs.isNotEmpty && tabs.first.isLastDone && tabs.first.isVariation;
    final summary = tabs.isNotEmpty
        ? summarizeSets(tabs.first.sets, tabs.first.trackingMode)
        : summarizeSets(widget.lastSets, widget.trackingMode);
    final line = [
      lastWasVariation ? 'Last (${tabs.first.name}): $summary' : 'Last: $summary',
      if (pr != null) 'PR $pr',
    ].join(' · ');

    final tabIdx = _tab.clamp(0, tabs.isEmpty ? 0 : tabs.length - 1);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        button: true,
        expanded: widget.expanded,
        child: InkWell(
          onTap: widget.onToggle,
          borderRadius: BorderRadius.circular(AppRadius.small),
          highlightColor: c.pressedOverlay,
          splashColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(children: [
              Flexible(
                child: Text(
                  line,
                  style: t.meta,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Icon(
                widget.expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: c.textMuted,
              ),
            ]),
          ),
        ),
      ),
      if (widget.expanded) ...[
        const SizedBox(height: AppSpace.xs),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: c.surfaceHigh,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (tabs.length > 1) ...[
              Segmented<int>(
                options: [
                  for (int i = 0; i < tabs.length; i++)
                    SegmentOption(i, '${tabs[i].name} · ${fmtShortDate(tabs[i].date)}'),
                ],
                selected: tabIdx,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: AppSpace.sm),
            ] else if (tabs.length == 1) ...[
              Text(
                '${tabs[0].name} · ${fmtShortDate(tabs[0].date)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.meta,
              ),
              const SizedBox(height: AppSpace.xs),
            ],
            if (lastWasVariation) ...[
              Text('Last done: ${tabs.first.name}', style: t.meta),
              const SizedBox(height: AppSpace.xs),
            ],
            _SetsTable(
              sets: tabs.isNotEmpty ? tabs[tabIdx].sets : widget.lastSets,
              trackingMode:
                  tabs.isNotEmpty ? tabs[tabIdx].trackingMode : widget.trackingMode,
            ),
          ]),
        ),
      ],
    ]);
  }
}

class _SetsTable extends StatelessWidget {
  final List<WorkoutSet> sets;
  final ExerciseTrackingMode trackingMode;
  const _SetsTable({required this.sets, required this.trackingMode});

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final isTimed = trackingMode == ExerciseTrackingMode.timed;
    final showWeight = trackingMode == ExerciseTrackingMode.weightedReps;
    return Column(children: [
      for (int i = 0; i < sets.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
          child: Row(children: [
            SizedBox(width: 24, child: Text('${i + 1}', style: t.meta)),
            if (showWeight)
              Expanded(child: Text('${fmtW(sets[i].weightKg)} kg', style: t.body)),
            Expanded(child: Text(
              isTimed ? fmtSec(sets[i].durationSeconds ?? 0) : '${showWeight ? '× ' : ''}${sets[i].reps} reps',
              style: showWeight ? t.meta : t.body,
            )),
            if (effectiveRir(sets[i].rir, sets[i].rpe) != null)
              Text('RIR ${fmtRir(effectiveRir(sets[i].rir, sets[i].rpe)!)}', style: t.meta),
          ]),
        ),
    ]);
  }
}
