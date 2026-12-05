import 'package:intl/intl.dart';

import '../../models/fasting.dart';

/// Text for the fasting screens. Pure, so tests can pin the copy.

String _two(int v) => v.toString().padLeft(2, '0');

/// A running time on the ring: "14:20" (hours:minutes), never negative.
String fastClock(Duration d) {
  final m = d.isNegative ? 0 : d.inMinutes;
  return '${m ~/ 60}:${_two(m % 60)}';
}

/// A fast's length: "16 h 05 m", "45 m".
String fastLength(Duration d) {
  final m = d.isNegative ? 0 : d.inMinutes;
  if (m < 60) return '$m m';
  return '${m ~/ 60} h ${_two(m % 60)} m';
}

/// A target: "16 h", "16 h 30 m".
String fastTarget(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${_two(m)} m';
}

/// A time of day: "20:00".
String clockTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// Minutes after midnight as "20:00".
String minuteOfDay(int minutes) =>
    '${_two((minutes ~/ 60) % 24)}:${_two(minutes % 60)}';

/// The day of [t] relative to [now]: "today", "yesterday", "tomorrow", or
/// "Thu 4 Dec".
String relativeDay(DateTime t, DateTime now) {
  final diff = fastingDateOnly(t).difference(fastingDateOnly(now)).inHours;
  final days = (diff / 24).round();
  return switch (days) {
    0 => 'today',
    -1 => 'yesterday',
    1 => 'tomorrow',
    _ => DateFormat('EEE d MMM').format(t),
  };
}

/// "20:00 yesterday", or just "20:00" for today.
String timeAndDay(DateTime t, DateTime now) {
  final day = relativeDay(t, now);
  return day == 'today' ? clockTime(t) : '${clockTime(t)} $day';
}

/// A history row's date: "Today", "Yesterday", "Thu 4 Dec".
String rowDate(DateTime t, DateTime now) {
  final d = relativeDay(t, now);
  return d[0].toUpperCase() + d.substring(1);
}

/// "2,600".
String kcal(num v) => NumberFormat.decimalPattern('en').format(v.round());

/// A fast-day type in sentence case.
String fastDayTypeLabel(FastDayType t) => switch (t) {
  FastDayType.modified => 'Modified',
  FastDayType.water => 'Water',
  FastDayType.timeRestricted => 'Time-restricted',
};

/// A logged status in sentence case.
String fastDayStatusLabel(FastDayStatus s) => switch (s) {
  FastDayStatus.done => 'Done',
  FastDayStatus.broken => 'Broken',
  FastDayStatus.skipped => 'Skipped',
};

/// The fast day's kcal line: "500 kcal", "Water only", "Normal calories".
String fastDayKcalLabel(FastDayType type, int? kcalTarget) => switch (type) {
  FastDayType.water => '0 kcal',
  FastDayType.timeRestricted => 'Normal calories',
  FastDayType.modified =>
    '${kcal(kcalTarget ?? kDefaultModifiedFastDayKcal)} kcal',
};
