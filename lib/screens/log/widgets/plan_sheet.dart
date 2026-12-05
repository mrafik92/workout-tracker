import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';
import 'session_top_bar.dart';

// ─── View model ─────────────────────────────────────────────────────────────
//
// The plan sheet does not read the session controller. The screen maps its
// `SessionItem`s to [PlanItem]s (one per item, in list order) and rebuilds
// the sheet when they change. Indices in every callback are positions in
// that list, which are the controller's item indices.

/// Where a plan item stands in the session.
enum PlanItemState {
  /// Every set logged (index before the current item).
  done,

  /// The item being lifted now. At most one per plan.
  current,

  /// Not started. Only these, after the current item, can be dragged.
  todo,

  /// Skipped as a whole. Treated as done for reordering: never dragged.
  skipped,
}

/// One logged set (or circuit round) under an exercise, shown when its row
/// is expanded. Tapping it calls [PlanSheet.onEditSet].
@immutable
class PlanLoggedSet {
  const PlanLoggedSet({required this.index, required this.label});

  /// The set index (standalone) or the round index (circuit exercise), as
  /// the screen's edit methods take it.
  final int index;

  /// "Set 1 · 82.5 kg × 8", "Round 2 · 0:45".
  final String label;
}

/// One exercise: a standalone item's exercise or one exercise of a circuit.
@immutable
class PlanExercise {
  const PlanExercise({
    required this.name,
    required this.summary,
    this.thumbnail,
    this.loggedSets = const [],
  });

  final String name;

  /// The line under the name: "Done · 50 kg × 8, 8, 7",
  /// "Set 3 of 3 · 82.5 kg × 8, 7", "3 sets · 8–12 reps", "Skipped".
  final String summary;

  /// The exercise's figure (48 square, clipped to the tile). Optional: a
  /// plain inset tile stands in when null.
  final Widget? thumbnail;

  /// The sets logged so far, for editing. Empty hides the expander.
  final List<PlanLoggedSet> loggedSets;
}

/// One row of the plan: a standalone exercise or a circuit with its
/// exercises.
@immutable
class PlanItem {
  /// A standalone exercise.
  const PlanItem.exercise({
    required this.id,
    required this.state,
    required PlanExercise this.exercise,
  }) : circuitName = null,
       circuitSummary = null,
       circuitExercises = const [];

  /// A circuit: [name] ("Circuit A"), [summary] ("Round 2 of 3"), and its
  /// exercises in order.
  const PlanItem.circuit({
    required this.id,
    required this.state,
    required String name,
    required String summary,
    required List<PlanExercise> exercises,
  }) : exercise = null,
       circuitName = name,
       circuitSummary = summary,
       circuitExercises = exercises;

  /// Stable key for reordering (`SessionItem.id`).
  final int id;
  final PlanItemState state;

  /// Set for a standalone exercise, null for a circuit.
  final PlanExercise? exercise;

  final String? circuitName;
  final String? circuitSummary;
  final List<PlanExercise> circuitExercises;

  bool get isCircuit => exercise == null;
  String get name => exercise?.name ?? circuitName!;
}

// ─── Sheet ──────────────────────────────────────────────────────────────────

/// The plan (session spec §4): the whole workout as a pull-up sheet. Open
/// it with `showAppSheet` in the session theme. Presentational: rows in,
/// callbacks out; the action sheets stay in the screen.
///
/// - Rows after the current one that are still to do carry a drag handle
///   and call [onReorder] with `ReorderableListView`'s raw indices, which
///   `ActiveSessionController.reorder` expects (it clamps again). Done,
///   skipped and current rows never move (`lib/screens/log/ARCHITECTURE.md`).
/// - The dots on a row call [onItemActions]; on a circuit's exercise,
///   [onCircuitExerciseActions].
/// - Tapping a row with logged sets expands them; tapping a set calls
///   [onEditSet]. Tapping a to-do row calls [onJump] when given.
///
/// The sheet does not hold the plan: the caller rebuilds it with new
/// [items] after every change (a reorder must rebuild in the same frame,
/// or the row snaps back).
class PlanSheet extends StatefulWidget {
  const PlanSheet({
    super.key,
    required this.title,
    required this.progress,
    this.elapsed,
    required this.items,
    required this.onReorder,
    required this.onItemActions,
    required this.onCircuitExerciseActions,
    required this.onEditSet,
    required this.onAddExercise,
    required this.onFinish,
    this.onJump,
  });

  /// The workout's name.
  final String title;

  /// The line under the title; see [progressLabel].
  final String progress;

  /// The session clock ("27:20"), top right.
  final String? elapsed;

  final List<PlanItem> items;

  /// `(oldIndex, newIndex)` as `ReorderableListView.onReorder` gives them.
  final void Function(int oldIndex, int newIndex) onReorder;

  /// The dots on an item (swap, skip, notes, remove).
  final ValueChanged<int> onItemActions;

  /// The dots on one exercise of a circuit: `(itemIndex, exerciseIndex)`.
  final void Function(int itemIndex, int exerciseIndex)
  onCircuitExerciseActions;

  /// A logged set was tapped: `(itemIndex, exerciseIndex, setIndex)`.
  /// [exerciseIndex] is null for a standalone exercise; for a circuit it is
  /// the exercise and [setIndex] the round.
  final void Function(int itemIndex, int? exerciseIndex, int setIndex)
  onEditSet;

  final VoidCallback onAddExercise;
  final VoidCallback onFinish;

  /// A to-do row was tapped: jump to that item. Optional.
  final ValueChanged<int>? onJump;

  /// "5 of 15 sets · 3 exercises to go".
  static String progressLabel({
    required int setsDone,
    required int setsTotal,
    required int exercisesToGo,
  }) {
    final sets = '$setsDone of $setsTotal sets';
    if (exercisesToGo <= 0) return sets;
    final noun = exercisesToGo == 1 ? 'exercise' : 'exercises';
    return '$sets · $exercisesToGo $noun to go';
  }

  @override
  State<PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<PlanSheet> {
  /// Expanded rows, keyed `"<itemId>"` or `"<itemId>/<exerciseIndex>"`.
  final Set<String> _expanded = {};

  void _toggle(String key) => setState(() {
    if (!_expanded.remove(key)) _expanded.add(key);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final mq = MediaQuery.of(context);
    final items = widget.items;
    final currentIdx = items.indexWhere(
      (i) => i.state == PlanItemState.current,
    );

    final hint = widget.onJump != null
        ? 'Tap an exercise to jump to it. The dots hold swap, skip, notes and remove.'
        : 'The dots hold swap, skip, notes and remove.';

    return Padding(
      padding: EdgeInsets.only(
        bottom: mq.viewInsets.bottom + mq.padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.sm),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.textFaint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.card,
              AppSpace.lg,
              AppSpace.card,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        style: t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        widget.progress,
                        style: t.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (widget.elapsed != null) ...[
                  const SizedBox(width: AppSpace.md),
                  Text(
                    widget.elapsed!,
                    key: const ValueKey('plan-elapsed'),
                    style: t.statSmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.card),
              proxyDecorator: (child, _, _) =>
                  Material(type: MaterialType.transparency, child: child),
              itemCount: items.length,
              onReorder: widget.onReorder,
              footer: Column(
                key: const ValueKey('plan-footer'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpace.sm),
                  TextAction(
                    label: 'Add exercise',
                    icon: Icons.add_rounded,
                    large: true,
                    onPressed: widget.onAddExercise,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                    ),
                    child: Text(hint, style: t.meta),
                  ),
                  const SizedBox(height: AppSpace.lg),
                ],
              ),
              itemBuilder: (context, i) {
                final item = items[i];
                final draggable =
                    item.state == PlanItemState.todo &&
                    currentIdx >= 0 &&
                    i > currentIdx;
                return Padding(
                  key: ValueKey('plan-item-${item.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: _PlanItemTile(
                    index: i,
                    item: item,
                    draggable: draggable,
                    expanded: _expanded,
                    onToggle: _toggle,
                    onItemActions: widget.onItemActions,
                    onCircuitExerciseActions: widget.onCircuitExerciseActions,
                    onEditSet: widget.onEditSet,
                    onJump: widget.onJump,
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.card,
              AppSpace.sm,
              AppSpace.card,
              AppSpace.card,
            ),
            child: SecondaryButton(
              label: 'Finish workout',
              expand: true,
              onPressed: widget.onFinish,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Rows ───────────────────────────────────────────────────────────────────

class _PlanItemTile extends StatelessWidget {
  const _PlanItemTile({
    required this.index,
    required this.item,
    required this.draggable,
    required this.expanded,
    required this.onToggle,
    required this.onItemActions,
    required this.onCircuitExerciseActions,
    required this.onEditSet,
    required this.onJump,
  });

  final int index;
  final PlanItem item;
  final bool draggable;
  final Set<String> expanded;
  final ValueChanged<String> onToggle;
  final ValueChanged<int> onItemActions;
  final void Function(int, int) onCircuitExerciseActions;
  final void Function(int, int?, int) onEditSet;
  final ValueChanged<int>? onJump;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = item.state;
    final current = state == PlanItemState.current;
    final itemKey = '${item.id}';

    final children = <Widget>[];
    if (!item.isCircuit) {
      final ex = item.exercise!;
      final open = expanded.contains(itemKey);
      children.add(
        PlanRow(
          name: ex.name,
          summary: ex.summary,
          thumbnail: ex.thumbnail,
          state: state,
          onTap: _tapFor(ex, itemKey),
          onActions: state == PlanItemState.done
              ? null
              : () => onItemActions(index),
          dragIndex: draggable ? index : null,
        ),
      );
      if (open) {
        children.addAll(
          ex.loggedSets.map(
            (s) => _LoggedSetRow(
              key: ValueKey('plan-set-${item.id}-${s.index}'),
              label: s.label,
              onTap: () => onEditSet(index, null, s.index),
            ),
          ),
        );
      }
    } else {
      children.add(
        PlanRow(
          name: item.circuitName!,
          summary: item.circuitSummary!,
          thumbnail: const Icon(Icons.repeat_rounded),
          state: state,
          onTap: state == PlanItemState.todo && onJump != null
              ? () => onJump!(index)
              : null,
          onActions: state == PlanItemState.done
              ? null
              : () => onItemActions(index),
          dragIndex: draggable ? index : null,
        ),
      );
      for (var e = 0; e < item.circuitExercises.length; e++) {
        final ex = item.circuitExercises[e];
        final key = '${item.id}/$e';
        final open = expanded.contains(key);
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.xl),
            child: PlanRow(
              name: ex.name,
              summary: ex.summary,
              thumbnail: ex.thumbnail,
              state: state,
              compact: true,
              onTap: ex.loggedSets.isEmpty ? null : () => onToggle(key),
              onActions: state == PlanItemState.done
                  ? null
                  : () => onCircuitExerciseActions(index, e),
              actionsLabel: '${ex.name} actions',
              dragIndex: null,
            ),
          ),
        );
        if (open) {
          children.addAll(
            ex.loggedSets.map(
              (s) => Padding(
                key: ValueKey('plan-set-${item.id}-$e-${s.index}'),
                padding: const EdgeInsets.only(left: AppSpace.xl),
                child: _LoggedSetRow(
                  label: s.label,
                  onTap: () => onEditSet(index, e, s.index),
                ),
              ),
            ),
          );
        }
      }
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: current ? c.surfaceHigh : null,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  VoidCallback? _tapFor(PlanExercise ex, String key) {
    if (ex.loggedSets.isNotEmpty) return () => onToggle(key);
    if (item.state == PlanItemState.todo && onJump != null) {
      return () => onJump!(index);
    }
    return null;
  }
}

/// One line of the plan: thumbnail, name, summary, then a check (done), an
/// optional [trailing] widget, the dots and the drag handle. The plan sheet
/// and the Ready view (`ready_view.dart`) both draw their rows with it.
///
/// Colours come from the nearest [SessionInk] when there is one (a stage
/// view inside a `StateFlood`), else from the theme (the plan sheet).
class PlanRow extends StatelessWidget {
  const PlanRow({
    super.key,
    required this.name,
    required this.summary,
    this.thumbnail,
    this.state = PlanItemState.todo,
    this.onTap,
    this.onActions,
    this.dragIndex,
    this.compact = false,
    this.actionsLabel,
    this.trailing,
    this.height,
    this.thumbnailSize,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.sm),
    this.divider = false,
  });

  final String name;
  final String summary;

  /// The figure or icon, clipped to a rounded inset tile.
  final Widget? thumbnail;
  final PlanItemState state;
  final VoidCallback? onTap;

  /// The dots; none when null.
  final VoidCallback? onActions;

  /// The index `ReorderableDragStartListener` gets; no handle when null.
  final int? dragIndex;

  /// A circuit's exercise: a shorter row and a smaller tile.
  final bool compact;
  final String? actionsLabel;

  /// Shown after the name and summary (the Ready view's change marker).
  final Widget? trailing;

  /// Overrides the row's height (68, or 56 when [compact]).
  final double? height;

  /// Overrides the tile's side (48, or 40 when [compact]).
  final double? thumbnailSize;

  /// Space at the row's left and right.
  final EdgeInsetsGeometry padding;

  /// A hairline above the row.
  final bool divider;

  /// The tile's side and the row's height at full size and compact.
  static const double thumbSize = 48;
  static const double compactThumbSize = 40;
  static const double rowHeight = 68;
  static const double compactRowHeight = 56;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final ink = SessionInk.maybeOf(context);
    final text = ink?.text ?? c.text;
    final muted = ink?.muted ?? c.textMuted;
    final tile = ink?.raised(context) ?? c.surfaceHigh;
    final success = ink?.success(context) ?? c.success;
    final current = state == PlanItemState.current;
    final finished =
        state == PlanItemState.done || state == PlanItemState.skipped;
    final thumb = thumbnailSize ?? (compact ? compactThumbSize : thumbSize);

    final nameStyle = t.body.copyWith(
      fontWeight: current ? FontWeight.w700 : FontWeight.w600,
      color: finished ? muted : text,
    );

    Widget row = Container(
      height: height ?? (compact ? compactRowHeight : rowHeight),
      padding: padding,
      decoration: divider
          ? BoxDecoration(
              border: Border(top: BorderSide(color: c.divider)),
            )
          : null,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Container(
              width: thumb,
              height: thumb,
              color: tile,
              alignment: Alignment.center,
              child: IconTheme.merge(
                data: IconThemeData(color: muted, size: 20),
                child: thumbnail ?? const SizedBox.shrink(),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: nameStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  summary,
                  style: t.meta.copyWith(color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (state == PlanItemState.done && !compact)
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpace.sm,
                right: AppSpace.md,
              ),
              child: Semantics(
                label: 'Done',
                child: Icon(Icons.check_rounded, size: 20, color: success),
              ),
            ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpace.sm),
            trailing!,
          ],
          if (onActions != null)
            IconAction.bare(
              icon: Icons.more_horiz_rounded,
              tooltip: actionsLabel ?? '$name actions',
              onPressed: onActions,
            ),
          if (dragIndex != null)
            ReorderableDragStartListener(
              index: dragIndex!,
              child: Semantics(
                label: 'Drag to reorder $name',
                child: SizedBox(
                  width: 32,
                  height: 44,
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 20,
                    color: muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap != null) {
      row = InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.button),
        highlightColor: ink?.pressedOverlay ?? c.pressedOverlay,
        splashColor: Colors.transparent,
        child: row,
      );
    }
    return Material(type: MaterialType.transparency, child: row);
  }
}

/// A logged set under an expanded row. Tap to edit it.
class _LoggedSetRow extends StatelessWidget {
  const _LoggedSetRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.small),
        highlightColor: c.pressedOverlay,
        splashColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            // Lines up with the name: row padding + thumbnail + gap.
            padding: const EdgeInsets.fromLTRB(
              AppSpace.sm + PlanRow.thumbSize + AppSpace.md,
              0,
              AppSpace.sm,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: context.type.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.edit_outlined, size: 16, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
