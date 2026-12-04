/// A supplement's stored timing ("Pre-Workout") as the app writes it
/// (sentence case: "Pre-workout"). The stored value is left untouched so
/// existing rows keep matching the timing choices.
String taskTimingLabel(String timing) {
  final t = timing.trim();
  if (t.isEmpty) return t;
  return t[0].toUpperCase() + t.substring(1).toLowerCase();
}
