import 'package:flutter/material.dart';
import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../models/next_wod_result.dart';
import '../../../utils/rir_conversion.dart';
import '../models/session_models.dart';
import '../session_formatters.dart';
import '../../../widgets/exercise_media.dart';
import '../../../widgets/ui/ui.dart';
import 'session_common.dart';
import 'history_chip_row.dart';
import 'set_row.dart';
import 'check_circle_button.dart';

/// One exercise of the workout: a flat [AppCard] with the title, a muted
/// targets line, the tappable "Last: … · PR …" line, then one [SetRowItem]
/// per set. The current set is marked
/// by the accent ring on its field and ends in the 44 done toggle; the
/// suggestion follows in `accent`. Upcoming exercises that have not been
/// started fold down to their header.
class ExerciseCard extends StatelessWidget {
  final WodExerciseEntry entry;
  final CardState cardState;
  final int itemIndex;
  final int? dragIndex;
  final List<SetData> setData;
  final int currentSetIdx;
  final List<WorkoutSet> lastSets;
  final double? prKg;
  final int? prDurationSeconds;
  final Set<int> skippedSets;
  final bool isAdHoc;
  final bool timedRunning;
  final int timedElapsed;
  final bool timedStopped;
  final bool historyExpanded;
  final VoidCallback onToggleHistory;
  final void Function(int, SetData) onSetDataChanged;
  final VoidCallback? onDoneSet;
  final VoidCallback? onStartTimer;
  final VoidCallback? onStopTimer;
  final void Function(int) onSkipSet;
  final void Function(int) onEditSet;
  final VoidCallback onShowActions;
  /// Variation + original histories when this exercise was swapped in.
  final List<ExerciseHistory> historyTabs;
  /// Key on the (i) icon so the notes popover can grow out of it.
  final GlobalKey? infoIconKey;
  /// Tap on the figure beside the title: show it large. The figure is
  /// hidden when this is null or the exercise has nothing to show.
  final VoidCallback? onShowFigure;

  const ExerciseCard({super.key, 
    required this.entry, required this.cardState, required this.itemIndex,
    this.dragIndex,
    required this.setData, required this.currentSetIdx, required this.lastSets,
    required this.prKg, required this.prDurationSeconds, required this.skippedSets,
    required this.isAdHoc, required this.timedRunning, required this.timedElapsed,
    required this.timedStopped, required this.historyExpanded,
    required this.onToggleHistory, required this.onSetDataChanged,
    required this.onDoneSet, required this.onStartTimer, required this.onStopTimer,
    required this.onSkipSet, required this.onEditSet, required this.onShowActions,
    this.historyTabs = const [],
    this.infoIconKey,
    this.onShowFigure,
  });

  /// Screen-space rect of the widget behind [key], or null if not laid out.
  static Rect? _rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Shows the coaching note as a small popover that grows out of the (i) icon
  /// ([anchorKey]). Swipe it up or sideways (it shrinks back into the icon),
  /// or tap outside, to close. Swiping down does nothing.
  static void showCoachingNotes(
      BuildContext context, WodExerciseEntry entry, WodTemplateExercise te,
      {GlobalKey? anchorKey}) {
    final screen = MediaQuery.sizeOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final rect = _rectOf(anchorKey);
    final anchor = rect?.center ?? Offset(screen.width / 2, topInset + 56);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close coaching note',
      barrierColor: context.colors.scrim,
      transitionDuration: const Duration(milliseconds: 220),
      // The popover animates itself (scale from the icon), so no default fade.
      transitionBuilder: (ctx, anim, _, child) => child,
      pageBuilder: (ctx, anim, _) => _CoachingNotePopover(
        animation: anim,
        anchor: anchor,
        anchorBottom: rect?.bottom ?? anchor.dy + 16,
        note: te.notes!,
        onClose: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  /// "3 sets · 6–10 reps · target RIR 2" (timed: "3 sets · 0:30").
  static String targetLine(WodExerciseEntry entry, {bool isAdHoc = false}) {
    final te = entry.templateExercise;
    final rir = effectiveRir(te.targetRir, te.targetRpe);
    final reps = te.repRangeMin == te.repRangeMax
        ? '${te.repRangeMax} reps'
        : '${te.repRangeMin}–${te.repRangeMax} reps';
    return [
      if (isAdHoc) 'Added',
      '${te.targetSets} ${te.targetSets == 1 ? 'set' : 'sets'}',
      entry.exercise.isTimedMode ? fmtSec(te.repRangeMin) : reps,
      if (rir != null) 'target RIR ${fmtRir(rir)}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final te = entry.templateExercise;
    final mode = entry.exercise.mode;
    final isTimed = entry.exercise.isTimedMode;
    final isActive = cardState == CardState.active;
    final isDone = cardState == CardState.completed;
    // An upcoming exercise that has not been started folds down to its
    // title and targets; its rows appear once it becomes the current one.
    final collapsed = cardState == CardState.upcoming &&
        currentSetIdx == 0 &&
        skippedSets.isEmpty;
    final hasNotes = te.notes != null && te.notes!.isNotEmpty;

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header: title, PR badge, notes / drag / more.
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (onShowFigure != null && exerciseHasMedia(entry.exercise)) ...[
            Semantics(
              button: true,
              label: 'Show how ${entry.exercise.name} moves',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: onShowFigure,
                child: ExerciseMedia(
                  exercise: entry.exercise,
                  size: ExerciseMedia.thumbSize,
                  // Only the current exercise moves; the rest hold still.
                  animate: isActive,
                  radius: AppRadius.tile,
                ),
              ),
            ),
            const SizedBox(width: AppSpace.md),
          ],
          Expanded(
            child: Text(
              entry.exercise.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.headline.copyWith(color: isDone ? c.textMuted : c.text),
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          if (hasNotes)
            IconAction.bare(
              key: infoIconKey,
              icon: Icons.info_outline_rounded,
              tooltip: 'Coaching note',
              onPressed: () => showCoachingNotes(context, entry, te, anchorKey: infoIconKey),
            ),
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
            tooltip: 'Exercise actions',
            onPressed: onShowActions,
          ),
        ]),
        Text(targetLine(entry, isAdHoc: isAdHoc), style: t.meta),
        HistoryChipRow(
          lastSets: lastSets,
          isTimed: isTimed,
          trackingMode: mode,
          prKg: prKg, prDurationSeconds: prDurationSeconds,
          expanded: historyExpanded, onToggle: onToggleHistory,
          tabs: historyTabs,
        ),
        if (!collapsed) ...[
          const SizedBox(height: AppSpace.sm),
          // Set rows
          ...List.generate(te.targetSets, (setIdx) {
            final isSetSkipped = skippedSets.contains(setIdx);
            final isSetActive = isActive && setIdx == currentSetIdx;
            final isSetDone = (!isSetSkipped && setIdx < currentSetIdx) ||
                (isDone && !isSetSkipped);
            return SetRowItem(
              key: ValueKey('set-${te.exerciseId}-$itemIndex-$setIdx'),
              setIndex: setIdx,
              isTimed: isTimed,
              trackingMode: mode,
              isActive: isSetActive, isDone: isSetDone, isSkipped: isSetSkipped,
              canSkip: !isSetActive && !isSetDone && !isSetSkipped && isActive,
              data: setIdx < setData.length ? setData[setIdx] : SetData(weightKg: 0, reps: 0),
              suggestion: entry.suggestion,
              onChanged: isSetActive ? (data) => onSetDataChanged(setIdx, data) : null,
              onSkip: () => onSkipSet(setIdx),
              onEdit: isSetDone ? () => onEditSet(setIdx) : null,
              doneControl: isSetActive && onDoneSet != null && !isTimed
                  ? CheckCircleButton(
                      key: ValueKey('check-${entry.exercise.id}-$currentSetIdx'),
                      semanticLabel: 'Set ${setIdx + 1} done',
                      onDone: onDoneSet!,
                    )
                  : null,
            );
          }),
          if (isActive && suggestionText(entry.suggestion) != null) ...[
            const SizedBox(height: AppSpace.sm),
            SuggestionLine(suggestion: entry.suggestion),
          ],
          // Timed sets are logged by their timer.
          if (isActive && onDoneSet != null && isTimed) ...[
            const SizedBox(height: AppSpace.md),
            TimedSetInput(
              running: timedRunning, elapsed: timedElapsed, stopped: timedStopped,
              target: te.repRangeMin, isCircuit: false,
              onStart: onStartTimer ?? () {}, onStop: onStopTimer ?? () {},
            ),
          ],
        ],
      ]),
    );
  }
}


/// Small note-only popover that scales out of / back into the (i) icon.
class _CoachingNotePopover extends StatefulWidget {
  final Animation<double> animation;
  final Offset anchor; // centre of the (i) icon, in screen coordinates
  final double anchorBottom;
  final String note;
  final VoidCallback onClose;

  const _CoachingNotePopover({
    required this.animation,
    required this.anchor,
    required this.anchorBottom,
    required this.note,
    required this.onClose,
  });

  @override
  State<_CoachingNotePopover> createState() => _CoachingNotePopoverState();
}

class _CoachingNotePopoverState extends State<_CoachingNotePopover> {
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  Offset _drag = Offset.zero;

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  void _onPanEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    // Up or sideways dismisses; downward movement is ignored.
    final dismiss = _drag.dy < -40 || _drag.dx.abs() > 60 || v.dy < -400 || v.dx.abs() > 600;
    if (dismiss) {
      widget.onClose();
    } else {
      setState(() => _drag = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width - 32 < 280.0 ? screen.width - 32 : 280.0;
    final left = (widget.anchor.dx - width / 2).clamp(16.0, screen.width - 16 - width);
    final top = widget.anchorBottom + 8;
    final caretX = (widget.anchor.dx - left - 6).clamp(14.0, width - 26);

    final c = context.colors;
    final fill = c.surfaceHigh;

    final card = Container(
      constraints: BoxConstraints(maxHeight: screen.height * 0.4),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.md),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: SingleChildScrollView(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: AppSpace.sm),
              child: Icon(Icons.info_outline_rounded, size: 16, color: c.textMuted),
            ),
            Expanded(child: Text(widget.note, style: context.type.body)),
          ],
        ),
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned(
          left: left,
          top: top,
          width: width,
          child: AnimatedBuilder(
            animation: _curved,
            builder: (context, child) {
              final t = _curved.value.clamp(0.0, 1.0);
              return Opacity(
                opacity: t,
                // Scale about the icon's centre so it grows out of / shrinks
                // back into the (i).
                child: Transform.scale(
                  scale: 0.02 + 0.98 * t,
                  origin: Offset(widget.anchor.dx - left, widget.anchor.dy - top),
                  child: child,
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => setState(() {
                _drag = Offset(_drag.dx + d.delta.dx, (_drag.dy + d.delta.dy).clamp(double.negativeInfinity, 0.0));
              }),
              onPanEnd: _onPanEnd,
              child: Transform.translate(
                offset: _drag,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                    top: -5,
                    left: caretX,
                    child: Transform.rotate(
                      angle: 0.785398,
                      child: Container(width: 12, height: 12, color: fill),
                    ),
                  ),
                  card,
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
