import 'package:flutter/material.dart';

import '../../../models/fasting.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// How many days the day wheel offers so [from] can be picked: at least the
/// last week, at most a year.
int fastWheelDays(DateTime from, DateTime now) {
  final span =
      (fastingDateOnly(now).difference(fastingDateOnly(from)).inHours / 24)
          .round();
  return (span + 1).clamp(7, 366);
}

/// Opens a sheet with a day : hour : minute wheel for a fast's start or end
/// ("Started", "Ended at"). The day column covers the [days] days up to
/// [now] (today last). Returns the picked time, or null when dismissed.
///
/// A pick after [now] is clamped to [now]: a fast cannot start or end in
/// the future.
Future<DateTime?> showFastDateTimeSheet(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime now,
  int days = 7,
}) {
  final today = fastingDateOnly(now);
  final first = fastingAddDays(today, -(days - 1));
  final initialDay = fastingDateOnly(initial);
  var dayIndex = initialDay.isBefore(first)
      ? 0
      : (initialDay.difference(first).inHours / 24).round().clamp(0, days - 1);
  var h = initial.hour;
  var m = initial.minute;
  return showAppSheet<DateTime>(
    context,
    builder: (ctx) => AppSheet(
      title: title,
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () {
          final d = fastingAddDays(first, dayIndex);
          final picked = DateTime(d.year, d.month, d.day, h, m);
          Navigator.pop(ctx, picked.isAfter(now) ? now : picked);
        },
      ),
      child: WheelPicker(
        separators: const ['', ':'],
        columns: [
          WheelColumn(
            itemCount: days,
            width: 140,
            label: (i) => rowDate(fastingAddDays(first, i), now),
            initialIndex: dayIndex,
            onChanged: (i) => dayIndex = i,
          ),
          WheelColumn(
            itemCount: 24,
            looping: true,
            width: 64,
            label: _two,
            initialIndex: h,
            onChanged: (i) => h = i,
          ),
          WheelColumn(
            itemCount: 60,
            looping: true,
            width: 64,
            label: _two,
            initialIndex: m,
            onChanged: (i) => m = i,
          ),
        ],
      ),
    ),
  );
}

/// Opens a sheet with an hours : minutes wheel for a time of day ("Usually
/// starts"). Returns minutes after midnight, or null when dismissed.
Future<int?> showMinuteOfDaySheet(
  BuildContext context, {
  required String title,
  required int initial,
}) {
  var h = (initial ~/ 60) % 24;
  var m = initial % 60;
  return showAppSheet<int>(
    context,
    builder: (ctx) => AppSheet(
      title: title,
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.pop(ctx, h * 60 + m),
      ),
      child: WheelPicker(
        separators: const [':'],
        columns: [
          WheelColumn(
            itemCount: 24,
            looping: true,
            label: _two,
            initialIndex: h,
            onChanged: (i) => h = i,
          ),
          WheelColumn(
            itemCount: 60,
            looping: true,
            label: _two,
            initialIndex: m,
            onChanged: (i) => m = i,
          ),
        ],
      ),
    ),
  );
}
