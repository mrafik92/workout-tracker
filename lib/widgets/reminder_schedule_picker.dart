import 'package:flutter/material.dart';

import 'ui/ui.dart';

const _weekdayShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _twoDigits(int v) => v.toString().padLeft(2, '0');

/// The reminder block of a form (a supplement, a flash workout):
/// - a "Reminder" switch (white when on);
/// - the time as a [ValueField] that opens a wheel sheet (hours : minutes);
/// - the weekdays as seven [Choice]s (Mon..Sun, bit 0..6; an empty mask
///   means every day, 0x7F). At least one day always stays selected.
///
/// Data in, callbacks out: the form owns the values and saves them.
class ReminderSchedulePicker extends StatelessWidget {
  final bool enabled;
  final ValueChanged<bool> onEnabledChanged;
  final int hour;
  final int minute;
  final void Function(int hour, int minute) onTimeChanged;
  final int daysMask;
  final ValueChanged<int> onDaysChanged;

  const ReminderSchedulePicker({
    super.key,
    required this.enabled,
    required this.onEnabledChanged,
    required this.hour,
    required this.minute,
    required this.onTimeChanged,
    required this.daysMask,
    required this.onDaysChanged,
  });

  Future<void> _pickTime(BuildContext context) async {
    // Drop focus so the keyboard does not come back when the sheet closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showReminderTimeSheet(
      context,
      hour: hour,
      minute: minute,
    );
    if (picked != null) onTimeChanged(picked.$1, picked.$2);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final effectiveMask = (daysMask & 0x7F) == 0 ? 0x7F : (daysMask & 0x7F);
    final everyDay = effectiveMask == 0x7F;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.md,
      children: [
        Row(
          children: [
            Expanded(child: Text('Reminder', style: t.body)),
            Switch(value: enabled, onChanged: onEnabledChanged),
          ],
        ),
        if (enabled) ...[
          LabeledField(
            label: 'Time',
            child: ValueField(
              value: '${_twoDigits(hour)}:${_twoDigits(minute)}',
              semanticLabel: 'Reminder time',
              onTap: () => _pickTime(context),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.xs,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Days', style: t.meta)),
                  if (everyDay)
                    Text('Every day', style: t.meta)
                  else
                    TextAction(
                      label: 'Select all',
                      dense: true,
                      onPressed: () => onDaysChanged(0x7F),
                    ),
                ],
              ),
              Row(
                spacing: AppSpace.xs,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Semantics(
                        label: _weekdayNames[i],
                        child: Choice(
                          label: _weekdayShort[i],
                          fill: true,
                          selected: (effectiveMask & (1 << i)) != 0,
                          onSelected: (_) {
                            final next = effectiveMask ^ (1 << i);
                            // Keep at least one day selected.
                            if (next != 0) onDaysChanged(next);
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Opens the "Reminder time" sheet: an hours : minutes [WheelPicker] whose
/// columns loop, and a Done button. Returns `(hour, minute)` on Done, null
/// when the sheet is dismissed.
Future<(int, int)?> showReminderTimeSheet(
  BuildContext context, {
  required int hour,
  required int minute,
}) {
  var h = hour.clamp(0, 23);
  var m = minute.clamp(0, 59);
  return showAppSheet<(int, int)>(
    context,
    builder: (ctx) => AppSheet(
      title: 'Reminder time',
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.pop(ctx, (h, m)),
      ),
      child: WheelPicker(
        separators: const [':'],
        columns: [
          WheelColumn(
            itemCount: 24,
            looping: true,
            label: _twoDigits,
            initialIndex: h,
            onChanged: (i) => h = i,
          ),
          WheelColumn(
            itemCount: 60,
            looping: true,
            label: _twoDigits,
            initialIndex: m,
            onChanged: (i) => m = i,
          ),
        ],
      ),
    ),
  );
}
