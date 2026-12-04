import 'package:flutter/material.dart';

import '../../../database/app_database.dart';
import '../../../models/exercise_tracking_mode.dart';
import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';

// Shared pieces of the program-building screens (program setup, WOD setup,
// WOD exercise setup, the week view): how a prescription reads, the drag
// handle of a reorderable row, the YouTube mark and the weeks picker.

/// A rest or a duration in seconds: "45 s", "90 s", "2 min", "2:30".
String formatSeconds(int seconds) {
  if (seconds < 120) return '$seconds s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '$m min' : '$m:${s.toString().padLeft(2, '0')}';
}

/// The target of one set: "8–10 reps", "10 reps", or "30 s" for a timed
/// exercise (whose rep range stores seconds). [exercise] may be null while
/// the exercise list loads; the target then reads as reps.
String targetLabel(WodTemplateExercise te, Exercise? exercise) {
  if (exercise?.isTimedMode ?? false) return formatSeconds(te.repRangeMin);
  final min = te.repRangeMin;
  final max = te.repRangeMax;
  return min == max || min <= 0 ? '$max reps' : '$min–$max reps';
}

/// "3 sets", "1 set".
String setsLabel(int sets) => sets == 1 ? '1 set' : '$sets sets';

/// "RIR 2", or null when the exercise has no target effort.
String? targetRirLabel(WodTemplateExercise te) {
  final rir = effectiveRir(te.targetRir, te.targetRpe);
  return rir == null ? null : 'RIR ${fmtRir(rir)}';
}

/// One muted line that says what to do for an exercise:
/// "3 sets · 6–10 reps · RIR 2 · 90 s rest · 2 min after".
///
/// [sets] and [rest] are off for exercises inside a circuit, where the
/// circuit's rounds and rests apply instead.
String prescriptionLine(
  WodTemplateExercise te,
  Exercise? exercise, {
  bool sets = true,
  bool rest = true,
}) {
  final between = te.restBetweenSetsSeconds;
  final after = te.restSeconds;
  return [
    if (sets) setsLabel(te.targetSets),
    targetLabel(te, exercise),
    ?targetRirLabel(te),
    if (rest && between != null) '${formatSeconds(between)} rest',
    if (rest && after != null)
      after == 0 ? 'no rest after' : '${formatSeconds(after)} after',
  ].join(' · ');
}

/// The compact prescription of a summary row: "3 × 6–10 · RIR 2", or
/// "3 × 30 s" for a timed exercise. Inside a circuit (no sets) the target
/// alone: "12 reps", "30 s".
String compactPrescription(
  WodTemplateExercise te,
  Exercise? exercise, {
  bool sets = true,
}) {
  final timed = exercise?.isTimedMode ?? false;
  final String target;
  if (timed) {
    target = formatSeconds(te.repRangeMin);
  } else if (!sets) {
    target = targetLabel(te, exercise);
  } else {
    final min = te.repRangeMin;
    final max = te.repRangeMax;
    target = min == max || min <= 0 ? '$max' : '$min–$max';
  }
  return [
    sets ? '${te.targetSets} × $target' : target,
    ?targetRirLabel(te),
  ].join(' · ');
}

/// A circuit's settings as one muted line:
/// "3 rounds · no rest between exercises · 90 s between rounds".
String circuitLine(WodExerciseGroup group) {
  final betweenEx = group.restBetweenExercisesSeconds;
  return [
    group.rounds == 1 ? '1 round' : '${group.rounds} rounds',
    betweenEx > 0
        ? '${formatSeconds(betweenEx)} between exercises'
        : 'no rest between exercises',
    '${formatSeconds(group.restBetweenRoundsSeconds)} between rounds',
  ].join(' · ');
}

/// The name of a circuit, or "Circuit" when it has none.
String circuitName(String? name) =>
    name != null && name.trim().isNotEmpty ? name : 'Circuit';

/// The grip at the start of a reorderable row: a 20 drag icon in
/// `textFaint` with a 40 square touch target. Dragging starts at once.
class DragHandle extends StatelessWidget {
  const DragHandle({super.key, required this.index});

  /// The row's index in its `ReorderableListView`.
  final int index;

  @override
  Widget build(BuildContext context) {
    return ReorderableDragStartListener(
      index: index,
      child: Semantics(
        label: 'Reorder',
        child: SizedBox.square(
          dimension: 40,
          child: Icon(
            Icons.drag_indicator_rounded,
            size: 20,
            color: context.colors.textFaint,
          ),
        ),
      ),
    );
  }
}

/// The YouTube play mark, drawn in its brand red (the `youtube` token).
class YouTubeMark extends StatelessWidget {
  const YouTubeMark({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 20,
      height: 14,
      child: CustomPaint(painter: _YouTubePainter(c.youtube, c.onYoutube)),
    );
  }
}

class _YouTubePainter extends CustomPainter {
  const _YouTubePainter(this.fill, this.glyph);

  final Color fill;
  final Color glyph;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(3),
      ),
      Paint()..color = fill,
    );
    final path = Path()
      ..moveTo(size.width * 0.38, size.height * 0.22)
      ..lineTo(size.width * 0.72, size.height * 0.5)
      ..lineTo(size.width * 0.38, size.height * 0.78)
      ..close();
    canvas.drawPath(path, Paint()..color = glyph);
  }

  @override
  bool shouldRepaint(_YouTubePainter old) =>
      old.fill != fill || old.glyph != glyph;
}

/// A [ValueField] for a program's length in weeks, with ±1 steppers; a
/// tap opens a wheel of 1 to 104 weeks (or up to [weeks] when it is longer).
class WeeksField extends StatelessWidget {
  const WeeksField({super.key, required this.weeks, required this.onChanged});

  final int weeks;
  final ValueChanged<int> onChanged;

  static const int maxWeeks = 520;

  @override
  Widget build(BuildContext context) {
    return ValueField(
      value: '$weeks',
      unit: weeks == 1 ? 'week' : 'weeks',
      semanticLabel: 'Duration',
      onTap: () async {
        final picked = await _pick(context);
        if (picked != null) onChanged(picked);
      },
      onDecrement: weeks > 1 ? () => onChanged(weeks - 1) : null,
      onIncrement: weeks < maxWeeks ? () => onChanged(weeks + 1) : null,
    );
  }

  Future<int?> _pick(BuildContext context) {
    final count = weeks > 104 ? weeks : 104;
    var selected = weeks.clamp(1, count);
    return showAppSheet<int>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Duration',
        primary: PrimaryButton(
          label: 'Done',
          onPressed: () => Navigator.pop(ctx, selected),
        ),
        child: WheelPicker(
          unit: 'weeks',
          columns: [
            WheelColumn(
              itemCount: count,
              label: (i) => '${i + 1}',
              initialIndex: selected - 1,
              onChanged: (i) => selected = i + 1,
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a workout's name: a kit dialog with one text field. Returns
/// true when the user confirms.
Future<bool?> showWorkoutNameDialog(
  BuildContext context, {
  required String title,
  required TextEditingController controller,
  required String confirmLabel,
  String? hint,
}) {
  return showDialog<bool>(
    context: context,
    barrierColor: context.colors.scrim,
    builder: (ctx) => AppDialog(
      title: title,
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        style: ctx.type.body.copyWith(color: ctx.colors.text),
        decoration: InputDecoration(hintText: hint),
      ),
      confirmLabel: confirmLabel,
      onCancel: () => Navigator.pop(ctx, false),
      onConfirm: () => Navigator.pop(ctx, true),
    ),
  );
}
