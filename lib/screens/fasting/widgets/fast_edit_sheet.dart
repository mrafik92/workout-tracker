import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/fasting.dart';
import '../../../providers/fasting_actions.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';
import 'fast_time_sheet.dart';

/// Opens the edit sheet for fast [span] (spec §6.2): start and end times,
/// target, notes, and delete.
Future<void> showFastEditSheet(
  BuildContext context,
  FastSpan span, {
  DateTime? now,
}) => showAppSheet<void>(
  context,
  builder: (_) => FastEditSheet(span: span, now: now),
);

/// Opens the edit sheet for the logged fast day [log]: status, type, kcal,
/// notes, and delete.
Future<void> showFastDayEditSheet(
  BuildContext context,
  FastDayLog log, {
  DateTime? now,
}) => showAppSheet<void>(
  context,
  builder: (_) => FastDayEditSheet(log: log, now: now),
);

/// Shown under a target above 48 h, and at the end of the setup sheet
/// (spec §6.3).
const String kFastingSafetyNote =
    "Fasting isn't for everyone. Skip it if you're pregnant, diabetic or "
    'have a history of disordered eating, and check with a doctor before '
    'fasting longer than 24 h.';

/// Targets above this repeat [kFastingSafetyNote] inline.
const int kFastingSafetyInlineMinutes = 48 * 60;

class FastEditSheet extends ConsumerStatefulWidget {
  const FastEditSheet({super.key, required this.span, this.now});

  final FastSpan span;

  /// The current time; [DateTime.now] when null.
  final DateTime? now;

  @override
  ConsumerState<FastEditSheet> createState() => _FastEditSheetState();
}

class _FastEditSheetState extends ConsumerState<FastEditSheet> {
  late final DateTime _now = widget.now ?? DateTime.now();
  late DateTime _start = widget.span.startedAt;
  late DateTime? _end = widget.span.endedAt;
  late int _targetMinutes = widget.span.targetMinutes;
  late final TextEditingController _notes = TextEditingController(
    text: widget.span.notes ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  String? get _error {
    final end = _end;
    if (_start.isAfter(_now)) return "A fast can't start in the future.";
    if (end != null && !end.isAfter(_start)) {
      return 'The end is before the start.';
    }
    return null;
  }

  Future<void> _pickStart() async {
    final picked = await showFastDateTimeSheet(
      context,
      title: 'Started',
      initial: _start,
      now: _now,
      days: fastWheelDays(_start, _now),
    );
    if (picked != null && mounted) setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await showFastDateTimeSheet(
      context,
      title: 'Ended',
      initial: _end ?? _now,
      now: _now,
      days: fastWheelDays(_start, _now),
    );
    if (picked != null && mounted) setState(() => _end = picked);
  }

  void _stepTarget(int hours) => setState(
    () => _targetMinutes = (_targetMinutes + hours * 60).clamp(
      kMinFastTargetMinutes,
      kMaxFastTargetMinutes,
    ),
  );

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref
        .read(fastingActionsProvider)
        .editFast(
          widget.span.id,
          startedAt: _start,
          endedAt: _end,
          targetMinutes: _targetMinutes,
          notes: _notes.text,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showAppConfirm(
      context,
      title: 'Delete this fast?',
      message: 'It will be removed from your history and streak.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    await ref.read(fastingActionsProvider).deleteFast(widget.span.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final error = _error;
    final running = widget.span.isOpen;
    return AppSheet(
      title: 'Edit fast',
      subtitle: running
          ? 'Running · ${fastLength(_now.difference(_start))}'
          : fastLength((_end ?? _now).difference(_start)),
      primary: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save',
        onPressed: _saving || error != null ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          Row(
            spacing: AppSpace.md,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Started',
                  child: ValueField(
                    value: timeAndDay(_start, _now),
                    semanticLabel: 'Started',
                    onTap: _pickStart,
                  ),
                ),
              ),
              if (!running)
                Expanded(
                  child: LabeledField(
                    label: 'Ended',
                    child: ValueField(
                      value: _end == null ? '' : timeAndDay(_end!, _now),
                      semanticLabel: 'Ended',
                      onTap: _pickEnd,
                    ),
                  ),
                ),
            ],
          ),
          LabeledField(
            label: 'Goal',
            child: ValueField(
              value: fastTarget(_targetMinutes),
              semanticLabel: 'Goal',
              onDecrement: _targetMinutes > kMinFastTargetMinutes
                  ? () => _stepTarget(-1)
                  : null,
              onIncrement: _targetMinutes < kMaxFastTargetMinutes
                  ? () => _stepTarget(1)
                  : null,
            ),
          ),
          if (_targetMinutes > kFastingSafetyInlineMinutes)
            Text(kFastingSafetyNote, style: t.meta),
          LabeledField(
            label: 'Notes',
            hint: 'optional',
            child: TextField(
              controller: _notes,
              style: t.body,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
          if (error != null)
            Text(error, style: t.meta.copyWith(color: c.danger)),
          SecondaryButton.destructive(
            label: 'Delete fast',
            icon: Icons.delete_outline_rounded,
            onPressed: _saving ? null : _delete,
          ),
        ],
      ),
    );
  }
}

class FastDayEditSheet extends ConsumerStatefulWidget {
  const FastDayEditSheet({super.key, required this.log, this.now});

  final FastDayLog log;
  final DateTime? now;

  @override
  ConsumerState<FastDayEditSheet> createState() => _FastDayEditSheetState();
}

class _FastDayEditSheetState extends ConsumerState<FastDayEditSheet> {
  late final DateTime _now = widget.now ?? DateTime.now();
  late FastDayStatus _status = widget.log.status;
  late FastDayType _type = widget.log.type;
  late int _kcal = widget.log.type == FastDayType.modified
      ? widget.log.kcalTarget
      : kDefaultModifiedFastDayKcal;
  late final TextEditingController _notes = TextEditingController(
    text: widget.log.notes ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final notes = _notes.text.trim();
    await ref
        .read(fastingActionsProvider)
        .logFastDay(
          widget.log.day,
          _status,
          type: _type,
          kcal: _kcal,
          notes: notes.isEmpty ? null : notes,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showAppConfirm(
      context,
      title: 'Remove this log?',
      message: 'A planned fast day counts as done again once it has passed.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    await ref.read(fastingActionsProvider).deleteFastDay(widget.log.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppSheet(
      title: 'Fast day',
      subtitle: rowDate(widget.log.day, _now),
      primary: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save',
        onPressed: _saving ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          LabeledField(
            label: 'How it went',
            child: Segmented<FastDayStatus>(
              options: [
                for (final s in FastDayStatus.values)
                  SegmentOption(s, fastDayStatusLabel(s)),
              ],
              selected: _status,
              onChanged: (s) => setState(() => _status = s),
            ),
          ),
          LabeledField(
            label: 'Type',
            child: Segmented<FastDayType>(
              options: [
                for (final ty in FastDayType.values)
                  SegmentOption(ty, fastDayTypeLabel(ty)),
              ],
              selected: _type,
              onChanged: (ty) => setState(() => _type = ty),
            ),
          ),
          if (_type == FastDayType.modified)
            LabeledField(
              label: 'Calories',
              child: FastDayKcalField(
                kcal: _kcal,
                onChanged: (v) => setState(() => _kcal = v),
              ),
            ),
          LabeledField(
            label: 'Notes',
            hint: 'optional',
            child: TextField(
              controller: _notes,
              style: t.body,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
          SecondaryButton.destructive(
            label: 'Remove log',
            icon: Icons.delete_outline_rounded,
            onPressed: _saving ? null : _delete,
          ),
        ],
      ),
    );
  }
}

/// The kcal of a modified fast day: a [ValueField] stepping by 50 within
/// 200 to 800 (spec §2).
class FastDayKcalField extends StatelessWidget {
  const FastDayKcalField({
    super.key,
    required this.kcal,
    required this.onChanged,
  });

  final int kcal;
  final ValueChanged<int> onChanged;

  static const int step = 50;

  @override
  Widget build(BuildContext context) {
    return ValueField(
      value: '$kcal',
      unit: 'kcal',
      semanticLabel: 'Fast day calories',
      onDecrement: kcal > kMinModifiedFastDayKcal
          ? () => onChanged(
              (kcal - step).clamp(
                kMinModifiedFastDayKcal,
                kMaxModifiedFastDayKcal,
              ),
            )
          : null,
      onIncrement: kcal < kMaxModifiedFastDayKcal
          ? () => onChanged(
              (kcal + step).clamp(
                kMinModifiedFastDayKcal,
                kMaxModifiedFastDayKcal,
              ),
            )
          : null,
    );
  }
}
