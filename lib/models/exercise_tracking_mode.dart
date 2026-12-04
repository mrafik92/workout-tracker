import '../database/app_database.dart';

/// Unified tracking mode for exercises, replacing the legacy `isTimed` boolean.
enum ExerciseTrackingMode {
  weightedReps('weighted_reps', 'Weight + Reps', 'Weighted'),
  bodyweightReps('bodyweight_reps', 'Bodyweight (Reps)', 'Bodyweight'),
  timed('timed', 'Timed (Duration)', 'Timed');

  final String dbValue;
  final String label;
  final String shortLabel;

  const ExerciseTrackingMode(this.dbValue, this.label, this.shortLabel);

  static ExerciseTrackingMode fromDb(
    String? raw, {
    bool isTimedFallback = false,
  }) {
    if (isTimedFallback && (raw == null || raw == weightedReps.dbValue)) {
      return timed;
    }
    for (final mode in values) {
      if (mode.dbValue == raw) return mode;
    }
    return isTimedFallback ? timed : weightedReps;
  }

  /// SQL for the mode of the `exercises` row aliased [alias], with the same
  /// rule as [fromDb] (`tracking_mode`, falling back to the legacy
  /// `is_timed` flag), so raw queries and Dart never disagree (#25).
  /// Evaluates to one of the [dbValue]s.
  static String sqlOf(String alias) =>
      'CASE '
      "WHEN $alias.is_timed = 1 AND COALESCE($alias.tracking_mode, 'weighted_reps') = 'weighted_reps' THEN 'timed' "
      "WHEN $alias.tracking_mode IN ('weighted_reps', 'bodyweight_reps', 'timed') THEN $alias.tracking_mode "
      "WHEN $alias.is_timed = 1 THEN 'timed' "
      "ELSE 'weighted_reps' "
      'END';
}

extension ExerciseTrackingModeX on Exercise {
  ExerciseTrackingMode get mode =>
      ExerciseTrackingMode.fromDb(trackingMode, isTimedFallback: isTimed);

  bool get isWeightedReps => mode == ExerciseTrackingMode.weightedReps;
  bool get isBodyweightReps => mode == ExerciseTrackingMode.bodyweightReps;
  bool get isTimedMode => mode == ExerciseTrackingMode.timed;
}
