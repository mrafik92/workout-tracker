import '../../../models/wod_item.dart';

// ─── Local session data models ─────────────────────────────────────────────────

class SetData {
  double weightKg;
  int reps;
  int durationSeconds;
  /// Reps In Reserve — how many more reps could have been done (0 = failure).
  /// Replaces the old RPE field; lower is harder. Null = not recorded.
  double? rir;
  SetData({required this.weightKg, required this.reps, this.durationSeconds = 0, this.rir});
}

class SessionItem {
  final int id;
  WodItem wodItem;
  bool skipped;
  bool isAdHoc;
  /// Set when this item was swapped from another exercise (e.g. to a
  /// variation): the exercise it replaced, so its history can still be shown.
  int? originalExerciseId;
  final Set<int> skippedSets;
  /// Preserves partial set/round progress if this item is reordered out of the
  /// active slot before all of its sets are finished.
  int savedSetIdx;
  int savedCircuitExIdx;

  SessionItem({
    required this.id,
    required this.wodItem,
    this.skipped = false,
    this.isAdHoc = false,
    this.originalExerciseId,
    this.savedSetIdx = 0,
    this.savedCircuitExIdx = 0,
  }) : skippedSets = {};
}

enum CardState { active, completed, upcoming }

/// The stage of the session loop (spec 2026-12-04 §3): one set per screen.
///
/// - [ready]: the session is open but not started (spec 2026-12-05 §3): the
///   overview with its Start button. A new session begins here;
///   `ActiveSessionController.start` leaves it for [lift]. A session restored
///   from saved progress never comes back to it.
/// - [lift]: the set at the cursor is being performed; Done logs it.
/// - [rest]: the timed rest after a logged set.
/// - [setUp]: the timed walk to the next, different exercise (or circuit
///   station). It follows the rest, or the set directly when there is none.
/// - [hold]: a timed set is running.
/// - [finish]: the last set is logged; the summary is shown.
enum SessionStage { ready, lift, rest, setUp, hold, finish }
