import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/fasting.dart';
import '../../../providers/fasting_actions.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';
import 'fast_time_sheet.dart';

/// Opens the end sheet for the running fast [span] (spec §6.1): its length,
/// "Ended at" (now, changeable) and "End fast". Returns what happened, or
/// null when dismissed. Used by the Fasting screen and the Today card.
Future<EndFastResult?> showEndFastSheet(
  BuildContext context,
  FastSpan span, {
  DateTime? now,
}) => showAppSheet<EndFastResult>(
  context,
  builder: (_) => EndFastSheet(span: span, now: now),
);

class EndFastSheet extends ConsumerStatefulWidget {
  const EndFastSheet({super.key, required this.span, this.now});

  final FastSpan span;

  /// The default end time; the current time when null.
  final DateTime? now;

  @override
  ConsumerState<EndFastSheet> createState() => _EndFastSheetState();
}

class _EndFastSheetState extends ConsumerState<EndFastSheet> {
  late final DateTime _now = widget.now ?? DateTime.now();
  late DateTime _end = _now;
  bool _saving = false;

  FastSpan get _span => widget.span;

  bool get _endsBeforeStart => !_end.isAfter(_span.startedAt);

  Future<void> _pickEnd() async {
    final picked = await showFastDateTimeSheet(
      context,
      title: 'Ended at',
      initial: _end,
      now: _now,
      days: fastWheelDays(_span.startedAt, _now),
    );
    if (picked != null && mounted) setState(() => _end = picked);
  }

  Future<void> _endFast() async {
    setState(() => _saving = true);
    final result = await ref
        .read(fastingActionsProvider)
        .endFast(_span.id, at: _end);
    if (mounted) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final length = _end.difference(_span.startedAt);
    final reached = length >= _span.target;
    final tooShort = length < kMinSavedFastLength;
    final String? caption;
    Color? captionColor;
    if (_endsBeforeStart) {
      caption = 'The end is before the start.';
      captionColor = c.danger;
    } else if (tooShort) {
      caption = "Under a minute, so it won't be saved.";
    } else if (reached) {
      caption = 'Goal reached';
      captionColor = c.success;
    } else {
      caption = 'of ${fastTarget(_span.targetMinutes)}';
    }
    return AppSheet(
      title: 'End fast',
      subtitle: 'Started ${timeAndDay(_span.startedAt, _now)}',
      primary: PrimaryButton(
        label: _saving ? 'Ending…' : 'End fast',
        onPressed: _saving || _endsBeforeStart ? null : _endFast,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          StatBlock(
            label: 'Length',
            value: fastLength(length),
            caption: caption,
            captionColor: captionColor,
          ),
          LabeledField(
            label: 'Ended at',
            child: ValueField(
              value: timeAndDay(_end, _now),
              semanticLabel: 'Ended at',
              onTap: _pickEnd,
            ),
          ),
        ],
      ),
    );
  }
}
