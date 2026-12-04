/// Formatting shared by the Progress tab and the exercise history screen.
library;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A weight without a trailing ".0": 62.5 → "62.5", 100.0 → "100".
String fmtKg(double w) =>
    w == w.roundToDouble() ? w.toInt().toString() : w.toStringAsFixed(1);

/// A whole number (truncated) with thousands separators: 6562.5 → "6,562".
String fmtThousands(num v) {
  final s = v.toInt().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0 && s[i - 1] != '-') b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Seconds as "m:ss".
String fmtSeconds(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// "1 Dec 2026".
String fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// "Tue, 1 Dec".
String fmtWeekdayDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

/// "Dec 1", for chart axes.
String fmtAxisDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// "December 2026", for month group labels.
String fmtMonth(DateTime d) => '${_monthsLong[d.month - 1]} ${d.year}';
