import 'dart:math' show max;

import 'package:drift/drift.dart' show Value;

import '../../database/app_database.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../models/next_wod_result.dart';
import '../../models/weight_suggestion.dart';
import '../../models/wod_item.dart';
import '../../models/workout_progress.dart';
import '../../utils/rir_conversion.dart';
import 'models/session_models.dart';
import 'session_formatters.dart';

/// Snapshot of session progress used by the Review & Finish flow and the
/// incomplete-finish warning. Derived from the actual planned item structure
/// (standalone exercises + circuit exercises/rounds), current cursors, and
/// skip state — not from a single overall completion flag.
class SessionCompletionSummary {
  /// Total planned exercises (each circuit exercise counts individually).
  final int totalExercises;

  /// Exercises whose planned sets are all logged or skipped (resolved).
  final int resolvedExercises;

  /// Exercises resolved solely because the whole item was skipped.
  final int skippedExercises;

  /// Count of sets that hold real logged data (non-skipped, non-zero).
  final int setsLogged;

  /// Names of exercises that still have at least one unresolved planned set.
  final List<String> unfinishedExercises;

  const SessionCompletionSummary({
    required this.totalExercises,
    required this.resolvedExercises,
    required this.skippedExercises,
    required this.setsLogged,
    required this.unfinishedExercises,
  });

  /// True when no planned set remains neither logged nor skipped.
  bool get isComplete => unfinishedExercises.isEmpty;
}

/// What the screen should do after a set is marked done.
///
/// [startRest], [restSeconds] and [autoStartNext] describe the pre-loop
/// screen (a rest pill, and the 3-2-1 countdown between circuit stations).
/// The session loop (spec 2026-12-04 §3) reads [restStageSeconds],
/// [setupSeconds] and [nextStage] instead. They differ only between circuit
/// stations, where the loop has no rest and a set-up instead.
class DoneSetOutcome {
  /// Start the rest timer for [restSeconds].
  final bool startRest;
  final int restSeconds;

  /// Start the circuit countdown for the next exercise instead of resting.
  final bool autoStartNext;

  /// Length of the loop's Rest stage after this set; 0 means no Rest.
  final int restStageSeconds;

  /// Length of the Set up stage that follows the rest (or the set, when
  /// there is no rest); 0 means no Set up.
  final int setupSeconds;

  /// The set just logged was the last one of the workout.
  final bool workoutDone;

  const DoneSetOutcome({
    required this.startRest,
    required this.restSeconds,
    required this.autoStartNext,
    this.restStageSeconds = 0,
    this.setupSeconds = 0,
    this.workoutDone = false,
  });

  /// The stage the loop enters right after the set is logged.
  SessionStage get nextStage {
    if (workoutDone) return SessionStage.finish;
    if (restStageSeconds > 0) return SessionStage.rest;
    if (setupSeconds > 0) return SessionStage.setUp;
    return SessionStage.lift;
  }

  /// The stage the loop enters when the Rest stage ends.
  SessionStage get stageAfterRest {
    if (workoutDone) return SessionStage.finish;
    return setupSeconds > 0 ? SessionStage.setUp : SessionStage.lift;
  }
}

/// The set at the cursor, described for the screens that show what comes
/// next (Rest and Set up). Right after a set is done the cursor has already
/// moved, so during those stages this is the next set.
class UpcomingSet {
  /// Index of the session item that holds it.
  final int itemIdx;

  /// The exercise slot (for a circuit, the station).
  final WodExerciseEntry entry;

  /// Zero-based set index; for a circuit, the round.
  final int setIdx;

  /// Planned sets of the exercise; for a circuit, its rounds.
  final int totalSets;

  /// The prefilled values for the set, or null when the slot has none yet.
  final SetData? values;

  /// The station within the circuit, or null for a standalone exercise.
  final int? circuitExerciseIdx;

  const UpcomingSet({
    required this.itemIdx,
    required this.entry,
    required this.setIdx,
    required this.totalSets,
    required this.values,
    this.circuitExerciseIdx,
  });

  /// One-based set number, as in "set 3 of 3".
  int get setNumber => setIdx + 1;

  int get exerciseId => entry.templateExercise.exerciseId;
}

/// Set-up time between circuit stations when the circuit has no rest
/// between exercises (spec §3 "Circuits").
const int kCircuitStationSetupSeconds = 15;

/// Work time the Ready estimate counts for one set that is not timed
/// (spec 2026-12-05 §3 "Minutes").
const int kEstimatedSecondsPerSet = 45;

/// How a Ready row's change marker is drawn: [accent] for an increase,
/// [muted] for everything else (spec 2026-12-05 §3).
enum ReadyMarkerTone { accent, muted }

/// What a Ready row says the suggestion asks for today: "+2.5 kg", "+1 rep",
/// "+5 s", "Same", "New", "−2.5 kg".
class ReadyMarker {
  final String text;
  final ReadyMarkerTone tone;

  const ReadyMarker(this.text, this.tone);

  @override
  bool operator ==(Object other) =>
      other is ReadyMarker && other.text == text && other.tone == tone;

  @override
  int get hashCode => Object.hash(text, tone);

  @override
  String toString() => 'ReadyMarker($text, ${tone.name})';
}

/// The live workout's state and rules, without any UI (#44).
///
/// Owns the session items, the logged set values and the progress cursors,
/// and every rule that moves them: completion, advancing after a set,
/// skipping, reordering, removing, saving/restoring progress and building
/// the rows a finished session stores. `ActiveSessionScreen` holds one,
/// calls it inside `setState`, and keeps timers, audio, notifications and
/// sheets to itself. See `lib/screens/log/ARCHITECTURE.md`.
class ActiveSessionController {
  /// The session's items (standalone exercises and circuits), in order.
  final List<SessionItem> items = [];

  /// Logged values per card slot, keyed by the slot's template-exercise id
  /// (`WodExerciseEntry.templateExercise.id`), so the same exercise appearing
  /// twice in a session keeps two separate set lists (#41). Ad-hoc and
  /// swapped entries get unique negative ids from
  /// [newSyntheticTemplateExerciseId].
  final Map<int, List<SetData>> setData = {};

  // ── Progress cursors ─────────────────────────────────────────────────────
  int currentItemIdx = 0;
  int currentSetIdx = 0;
  int circuitExerciseIdx = 0;

  /// True once the last set of the last planned exercise has been marked
  /// done. Used so that ad-hoc exercises added afterwards become active.
  bool allExercisesDone = false;

  // ── Stage ────────────────────────────────────────────────────────────────

  /// The session-loop stage on screen. Saved with the progress; the screen
  /// moves it with [enterStage]. A new session begins in Ready and [start]
  /// leaves it; [applyProgress] puts a resumed session straight into the
  /// stage it was saved in.
  SessionStage stage = SessionStage.ready;

  /// When Start was pressed, in ms since epoch; null before Start, and after
  /// resuming progress that was saved without it. Saved with the progress.
  int? startedAtMs;

  /// Starts the workout: leaves Ready for Lift and records the start time
  /// ([nowMs], default now). Returns false and changes nothing when the
  /// session is not in Ready, so a second tap cannot start it twice.
  bool start({int? nowMs}) {
    if (stage != SessionStage.ready) return false;
    startedAtMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    enterStage(SessionStage.lift);
    return true;
  }

  /// When the current stage's timer ends, in ms since epoch; null for a
  /// stage without a timer (Lift, Finish).
  int? stageEndsAtMs;

  /// Enters [next]; [endsAtMs] is when its timer ends, if it has one.
  void enterStage(SessionStage next, {int? endsAtMs}) {
    stage = next;
    stageEndsAtMs = endsAtMs;
  }

  /// The stage to resume [saved] into at [nowMs]: the saved stage while its
  /// timer is still running, Lift when it has no stage, no end time, an
  /// unknown stage, or an end time that has passed (spec §5 "Resume").
  /// Never Ready: a saved session has been started.
  static SessionStage resumeStage(WorkoutProgress saved, {required int nowMs}) {
    final name = saved.stage;
    final endsAt = saved.stageEndsAtMs;
    if (name == null || endsAt == null || endsAt <= nowMs) {
      return SessionStage.lift;
    }
    final stage = SessionStage.values.asNameMap()[name] ?? SessionStage.lift;
    return stage == SessionStage.ready ? SessionStage.lift : stage;
  }

  int _nextItemId = 0;
  int _nextSyntheticTeId = -1;

  /// A fresh, unique [SessionItem.id].
  int newItemId() => _nextItemId++;

  /// An id for a template exercise that exists only in this session (ad-hoc
  /// adds and swaps). Negative so it never clashes with a real row id.
  int newSyntheticTemplateExerciseId() => _nextSyntheticTeId--;

  /// Adds the planned items of [result] as session items.
  void addPlannedItems(NextWodResult result) {
    items.addAll(
      result.items.map((i) => SessionItem(id: newItemId(), wodItem: i)),
    );
  }

  // ── Completion ───────────────────────────────────────────────────────────

  /// Completion is index-based: an item is completed when skipped or before
  /// the cursor, active at the cursor, upcoming after it.
  CardState cardStateFor(int i) {
    if (items[i].skipped) return CardState.completed;
    if (i < currentItemIdx) return CardState.completed;
    if (i == currentItemIdx) return CardState.active;
    return CardState.upcoming;
  }

  int nextNonSkippedSet(int itemIdx, int fromSet, int totalSets) {
    int next = fromSet;
    while (next < totalSets && items[itemIdx].skippedSets.contains(next)) {
      next++;
    }
    return next;
  }

  /// Whether a standalone exercise's set has been passed by the progress
  /// cursor (i.e. logged/done).
  bool standaloneSetLogged(int itemIdx, int setIdx) =>
      itemIdx < currentItemIdx ||
      (allExercisesDone && itemIdx == currentItemIdx) ||
      (itemIdx == currentItemIdx && setIdx < currentSetIdx) ||
      (itemIdx > currentItemIdx && setIdx < items[itemIdx].savedSetIdx);

  /// Whether a circuit slot (a given exercise in a given round) has been
  /// passed by the progress cursor.
  bool circuitSlotLogged(int itemIdx, int round, int exIdx) {
    if (itemIdx < currentItemIdx ||
        (allExercisesDone && itemIdx == currentItemIdx)) {
      return true;
    }
    final setIdx = itemIdx == currentItemIdx
        ? currentSetIdx
        : items[itemIdx].savedSetIdx;
    final circuitExIdx = itemIdx == currentItemIdx
        ? circuitExerciseIdx
        : items[itemIdx].savedCircuitExIdx;
    return round < setIdx || (round == setIdx && exIdx < circuitExIdx);
  }

  /// Moves the cursor to [nextItemIdx], resuming its saved set/round.
  void activateItemAt(int nextItemIdx) {
    currentItemIdx = nextItemIdx;
    if (nextItemIdx >= 0 && nextItemIdx < items.length) {
      final si = items[nextItemIdx];
      final totalSets = _totalSets(si);
      currentSetIdx = nextNonSkippedSet(nextItemIdx, si.savedSetIdx, totalSets)
          .clamp(0, (totalSets - 1).clamp(0, 999));
      circuitExerciseIdx = si.savedCircuitExIdx;
    } else {
      currentSetIdx = 0;
      circuitExerciseIdx = 0;
    }
  }

  static int _totalSets(SessionItem si) => switch (si.wodItem) {
        StandaloneWodExercise(:final entry) => entry.templateExercise.targetSets,
        WodCircuit(:final rounds) => rounds,
      };

  WodExerciseEntry get currentEntry {
    final item = items[currentItemIdx].wodItem;
    return switch (item) {
      StandaloneWodExercise(:final entry) => entry,
      WodCircuit(:final exercises) => exercises[circuitExerciseIdx],
    };
  }

  WodCircuit? get currentCircuit {
    final item = items[currentItemIdx].wodItem;
    return item is WodCircuit ? item : null;
  }

  bool get isCircuit => currentCircuit != null;

  String? get circuitName {
    final c = currentCircuit;
    if (c == null) return null;
    return (c.name != null && c.name!.isNotEmpty) ? c.name! : 'Circuit';
  }

  String? get circuitRoundLabel {
    final c = currentCircuit;
    if (c == null) return null;
    return 'Round ${currentSetIdx + 1} / ${c.rounds}';
  }

  String? get circuitContext {
    final name = circuitName;
    final round = circuitRoundLabel;
    if (name == null) return null;
    return '$name · $round';
  }

  String? get circuitNextLabel {
    final c = currentCircuit;
    if (c == null) return null;
    final isLastInRound = circuitExerciseIdx >= c.exercises.length - 1;
    final isLastRound = currentSetIdx >= c.rounds - 1;
    if (!isLastInRound) {
      return 'Next: ${c.exercises[circuitExerciseIdx + 1].exercise.name}';
    }
    if (!isLastRound) return 'Next round → ${c.exercises[0].exercise.name}';
    return null;
  }

  /// The set at the cursor: during Rest and Set up, the set that comes
  /// next. Null when the workout is done or nothing is left to do.
  UpcomingSet? get upcomingSet {
    if (allExercisesDone) return null;
    if (currentItemIdx < 0 || currentItemIdx >= items.length) return null;
    final si = items[currentItemIdx];
    if (si.skipped) return null;
    final (entry, total, exIdx) = switch (si.wodItem) {
      StandaloneWodExercise(:final entry) =>
        (entry, entry.templateExercise.targetSets, null),
      WodCircuit(:final exercises, :final rounds) =>
        (exercises[circuitExerciseIdx], rounds, circuitExerciseIdx),
    };
    final sets = setData[entry.templateExercise.id];
    return UpcomingSet(
      itemIdx: currentItemIdx,
      entry: entry,
      setIdx: currentSetIdx,
      totalSets: total,
      values: sets != null && currentSetIdx < sets.length
          ? sets[currentSetIdx]
          : null,
      circuitExerciseIdx: exIdx,
    );
  }

  // ── Set values ───────────────────────────────────────────────────────────

  /// Sets one value in a slot. Changing the current set's weight carries the
  /// new weight to later sets that still had the old one.
  void updateSet(int slotId, int setIndex, SetData data) {
    final list = setData[slotId]!;
    final oldWeight = list[setIndex].weightKg;
    list[setIndex] = data;
    if (setIndex == currentSetIdx && data.weightKg != oldWeight) {
      for (int i = setIndex + 1; i < list.length; i++) {
        if (list[i].weightKg == oldWeight) {
          list[i] = SetData(
            weightKg: data.weightKg,
            reps: list[i].reps,
            durationSeconds: list[i].durationSeconds,
            rir: list[i].rir,
          );
        }
      }
    }
  }

  /// Every logged, non-skipped set of [exerciseId] in this session, across
  /// all of its slots.
  Iterable<SetData> loggedSetDataForExercise(int exerciseId) sync* {
    for (int itemIdx = 0; itemIdx < items.length; itemIdx++) {
      final item = items[itemIdx];
      if (item.skipped) continue;
      switch (item.wodItem) {
        case StandaloneWodExercise(:final entry):
          if (entry.templateExercise.exerciseId != exerciseId) continue;
          final sets = setData[entry.templateExercise.id] ?? [];
          for (int setIdx = 0; setIdx < sets.length; setIdx++) {
            if (item.skippedSets.contains(setIdx)) continue;
            if (standaloneSetLogged(itemIdx, setIdx)) yield sets[setIdx];
          }
        case WodCircuit(:final rounds, :final exercises):
          for (int exIdx = 0; exIdx < exercises.length; exIdx++) {
            final entry = exercises[exIdx];
            if (entry.templateExercise.exerciseId != exerciseId) continue;
            final sets = setData[entry.templateExercise.id] ?? [];
            for (int round = 0; round < rounds && round < sets.length; round++) {
              if (circuitSlotLogged(itemIdx, round, exIdx)) yield sets[round];
            }
          }
      }
    }
  }

  // ── Done set ─────────────────────────────────────────────────────────────

  /// The first item at or after [from] that isn't skipped, or
  /// `items.length` when there is none.
  int _nextUnskippedItem(int from) {
    var i = from;
    while (i < items.length && items[i].skipped) {
      i++;
    }
    return i;
  }

  /// Advances the cursor past the current set (or circuit slot) and says
  /// what follows: rest, set-up, the next set or the end of the workout.
  ///
  /// [defaultRestSeconds] is the workout's rest, used when an item has no
  /// override. [setupSeconds] is the workout's set-up time, given when the
  /// next set is a different exercise; 0 (the default) turns Set up off.
  ///
  /// Rules (spec §3): the next set of the same exercise gets no set-up; a
  /// different next exercise gets [setupSeconds], unless it has the same
  /// `exerciseId` (the same exercise twice in a row); a circuit station
  /// change gets no rest and a set-up of `restBetweenExercisesSeconds`, or
  /// [kCircuitStationSetupSeconds] when that is 0; a round change gets
  /// `restBetweenRoundsSeconds` and no set-up; the last set of the workout
  /// gets neither. Skipped items are passed over.
  DoneSetOutcome advanceAfterDoneSet({
    required int defaultRestSeconds,
    int setupSeconds = 0,
  }) {
    final fromItemIdx = currentItemIdx;
    final fromExerciseId = currentEntry.templateExercise.exerciseId;
    final item = items[fromItemIdx].wodItem;
    final nextItemIdx = _nextUnskippedItem(fromItemIdx + 1);
    final isLastItem = nextItemIdx >= items.length;
    var startRest = true;
    var rest = defaultRestSeconds;
    var autoStartNext = false;
    var restStage = 0;
    var setup = 0;
    var finished = false;

    switch (item) {
      case StandaloneWodExercise(:final entry, :final restSeconds):
        final targetSets = entry.templateExercise.targetSets;
        final next =
            nextNonSkippedSet(fromItemIdx, currentSetIdx + 1, targetSets);
        if (next < targetSets) {
          currentSetIdx = next;
          items[fromItemIdx].savedSetIdx = next;
        } else if (!isLastItem) {
          activateItemAt(nextItemIdx);
        } else {
          finished = true;
        }
        rest = restSeconds ?? defaultRestSeconds;
        restStage = rest;

      case WodCircuit():
        final circuit = item;
        final isLastInRound =
            circuitExerciseIdx >= circuit.exercises.length - 1;
        final isLastRound = currentSetIdx >= circuit.rounds - 1;
        if (!isLastInRound) {
          circuitExerciseIdx++;
          items[fromItemIdx].savedCircuitExIdx = circuitExerciseIdx;
        } else if (!isLastRound) {
          circuitExerciseIdx = 0;
          currentSetIdx++;
          items[fromItemIdx].savedCircuitExIdx = 0;
          items[fromItemIdx].savedSetIdx = currentSetIdx;
        } else if (!isLastItem) {
          activateItemAt(nextItemIdx);
        } else {
          circuitExerciseIdx = 0;
          currentSetIdx = 0;
          finished = true;
        }
        if (finished) {
          // Neither rest nor set-up; handled below.
        } else if (!isLastInRound) {
          // Station change: the old screen rests (or counts down when there
          // is no rest); the loop walks to the next station instead.
          rest = circuit.restBetweenExercisesSeconds;
          if (rest == 0) {
            startRest = false;
            autoStartNext = true;
          }
          setup = rest > 0 ? rest : kCircuitStationSetupSeconds;
        } else if (!isLastRound) {
          rest = circuit.restBetweenRoundsSeconds;
          restStage = rest;
        } else {
          // Leaving the circuit for the next item, with the workout's rest.
          restStage = rest;
        }
    }

    if (finished) {
      startRest = false;
      allExercisesDone = true;
      restStage = 0;
      setup = 0;
    } else if (currentItemIdx != fromItemIdx) {
      final sameExercise =
          currentEntry.templateExercise.exerciseId == fromExerciseId;
      setup = sameExercise || setupSeconds < 0 ? 0 : setupSeconds;
    }

    return DoneSetOutcome(
      startRest: startRest,
      restSeconds: rest,
      autoStartNext: autoStartNext,
      restStageSeconds: restStage > 0 ? restStage : 0,
      setupSeconds: setup,
      workoutDone: finished,
    );
  }

  // ── Mutations ────────────────────────────────────────────────────────────

  /// Skips a whole item; if it was active, moves to the next unskipped one.
  void skipExercise(int itemIdx) {
    items[itemIdx].skipped = true;
    if (itemIdx == currentItemIdx) {
      int next = currentItemIdx + 1;
      while (next < items.length && items[next].skipped) {
        next++;
      }
      if (next < items.length) activateItemAt(next);
    }
  }

  /// Skips one set; if it was the current set, moves past it.
  void skipSet(int itemIdx, int setIdx) {
    items[itemIdx].skippedSets.add(setIdx);
    if (itemIdx == currentItemIdx && setIdx == currentSetIdx) {
      final totalSets = _totalSets(items[itemIdx]);
      final next = nextNonSkippedSet(itemIdx, currentSetIdx + 1, totalSets);
      if (next >= totalSets) {
        final nextItem = currentItemIdx + 1;
        if (nextItem < items.length) activateItemAt(nextItem);
      } else {
        currentSetIdx = next;
        items[itemIdx].savedSetIdx = next;
      }
    }
  }

  /// Moves an item by drag-and-drop. Returns whether anything moved.
  ///
  /// Completed items (indices before the cursor) never move and nothing can
  /// be dropped among them; the cursor index stays fixed, so the completed
  /// region never changes and whichever item lands in the active slot becomes
  /// current. Sets [activeItemChanged] when that is a different item.
  ({bool moved, bool activeItemChanged}) reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    if (oldIndex < currentItemIdx) {
      return (moved: false, activeItemChanged: false);
    }
    if (newIndex < currentItemIdx) newIndex = currentItemIdx;
    if (newIndex == oldIndex) return (moved: false, activeItemChanged: false);

    final prevActive = items[currentItemIdx];
    prevActive.savedSetIdx = currentSetIdx;
    prevActive.savedCircuitExIdx = circuitExerciseIdx;

    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);

    final changed = !identical(items[currentItemIdx], prevActive);
    if (changed) activateItemAt(currentItemIdx);
    return (moved: true, activeItemChanged: changed);
  }

  /// Removes an item from this session, keeping the cursor on the same item
  /// where possible.
  void removeItem(int i) {
    items.removeAt(i);
    if (currentItemIdx > i) currentItemIdx--;
    currentItemIdx = currentItemIdx.clamp(0, (items.length - 1).clamp(0, 999));
  }

  /// Removes one exercise from a circuit (session-only). Removing the last
  /// remaining exercise removes the whole circuit. Keeps the circuit cursor
  /// consistent when the active circuit is edited. Returns false when the
  /// indices don't point at a circuit exercise.
  bool removeCircuitExercise(int itemIdx, int exIdx) {
    if (itemIdx < 0 || itemIdx >= items.length) return false;
    final si = items[itemIdx];
    final circuit = si.wodItem;
    if (circuit is! WodCircuit) return false;
    if (exIdx < 0 || exIdx >= circuit.exercises.length) return false;

    if (circuit.exercises.length <= 1) {
      removeItem(itemIdx);
      return true;
    }

    final newExercises = List<WodExerciseEntry>.from(circuit.exercises)
      ..removeAt(exIdx);
    si.wodItem = WodCircuit(
      groupId: circuit.groupId,
      name: circuit.name,
      rounds: circuit.rounds,
      restBetweenExercisesSeconds: circuit.restBetweenExercisesSeconds,
      restBetweenRoundsSeconds: circuit.restBetweenRoundsSeconds,
      exercises: newExercises,
    );
    if (itemIdx == currentItemIdx) {
      if (exIdx < circuitExerciseIdx) circuitExerciseIdx--;
      circuitExerciseIdx = circuitExerciseIdx.clamp(0, newExercises.length - 1);
    }
    return true;
  }

  // ── Save / restore ───────────────────────────────────────────────────────

  /// The progress to save so this session can be resumed.
  WorkoutProgress toProgress({required int savedAtMs}) => WorkoutProgress(
        itemIdx: currentItemIdx,
        setIdx: currentSetIdx,
        circuitExIdx: circuitExerciseIdx,
        sets: {
          for (final e in setData.entries)
            e.key: [
              for (final s in e.value)
                SavedSet(
                  weightKg: s.weightKg,
                  reps: s.reps,
                  durationSeconds: s.durationSeconds,
                  rir: s.rir,
                ),
            ],
        },
        items: [
          for (final si in items)
            switch (si.wodItem) {
              StandaloneWodExercise(:final entry) => SavedItem.standalone(
                  exerciseId: entry.templateExercise.exerciseId,
                  isAdHoc: si.isAdHoc,
                  skipped: si.skipped,
                  skippedSets: si.skippedSets.toList(),
                  slots: [_savedSlot(entry)],
                ),
              WodCircuit(:final groupId, :final exercises) => SavedItem.circuit(
                  groupId: groupId,
                  skipped: si.skipped,
                  slots: [for (final e in exercises) _savedSlot(e)],
                ),
            },
        ],
        savedAtMs: savedAtMs,
        stage: stage.name,
        stageEndsAtMs: stageEndsAtMs,
        startedAtMs: startedAtMs,
      );

  static SavedSlot _savedSlot(WodExerciseEntry e) => SavedSlot(
        templateExerciseId: e.templateExercise.id,
        exerciseId: e.templateExercise.exerciseId,
      );

  /// Restores saved values, cursors and skip state onto the planned items.
  ///
  /// Skip state is restored by position, and only when the item count still
  /// matches; reorders and ad-hoc items are not restored. The stage comes
  /// back as [resumeStage] decides at [nowMs] (default: now).
  void applyProgress(WorkoutProgress saved, {int? nowMs}) {
    final resumed = resumeStage(saved,
        nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch);
    enterStage(
      resumed,
      endsAtMs: resumed == SessionStage.lift ? null : saved.stageEndsAtMs,
    );
    startedAtMs = saved.startedAtMs;
    for (final entry in _savedSetsBySlot(saved).entries) {
      setData[entry.key] = [
        for (final s in entry.value)
          SetData(
            weightKg: s.weightKg,
            reps: s.reps,
            durationSeconds: s.durationSeconds,
            rir: s.rir,
          ),
      ];
    }
    currentItemIdx = saved.itemIdx;
    currentSetIdx = saved.setIdx;
    circuitExerciseIdx = saved.circuitExIdx;

    final savedItems = saved.items;
    if (savedItems.length == items.length) {
      for (int i = 0; i < savedItems.length; i++) {
        items[i].skipped = savedItems[i].skipped;
        items[i].skippedSets.addAll(savedItems[i].skippedSets);
      }
    }
  }

  /// Saved set lists keyed by slot. Version 1 keyed them by exercise id;
  /// those go to the first slot using that exercise (#41).
  Map<int, List<SavedSet>> _savedSetsBySlot(WorkoutProgress saved) {
    if (saved.version >= 2) return saved.sets;
    final bySlot = <int, List<SavedSet>>{};
    for (final si in items) {
      final entries = switch (si.wodItem) {
        StandaloneWodExercise(:final entry) => [entry],
        WodCircuit(:final exercises) => exercises,
      };
      for (final e in entries) {
        final sets = saved.sets[e.templateExercise.exerciseId];
        if (sets == null) continue;
        if (bySlot.values.any((v) => identical(v, sets))) continue;
        bySlot[e.templateExercise.id] = sets;
      }
    }
    return bySlot;
  }

  // ── Review & finish ──────────────────────────────────────────────────────

  /// Completion snapshot from the planned structure, the cursors and skip
  /// state. Skipped items/sets count as resolved (FR-006/FR-007).
  SessionCompletionSummary completionSummary() {
    int total = 0;
    int resolved = 0;
    int skipped = 0;
    int setsLogged = 0;
    final unfinished = <String>[];

    bool hasValue(SetData s, bool isTimed) =>
        isTimed ? s.durationSeconds > 0 : s.reps > 0;

    for (int itemIdx = 0; itemIdx < items.length; itemIdx++) {
      final si = items[itemIdx];
      final itemSkipped = si.skipped;
      switch (si.wodItem) {
        case StandaloneWodExercise(:final entry):
          total++;
          final targetSets = entry.templateExercise.targetSets;
          final isTimed = entry.exercise.isTimedMode;
          final sets = setData[entry.templateExercise.id] ?? const <SetData>[];
          if (itemSkipped) {
            skipped++;
            resolved++;
            continue;
          }
          bool anyUnfinished = false;
          for (int setIdx = 0; setIdx < targetSets; setIdx++) {
            if (si.skippedSets.contains(setIdx)) continue;
            if (standaloneSetLogged(itemIdx, setIdx)) {
              if (setIdx < sets.length && hasValue(sets[setIdx], isTimed)) {
                setsLogged++;
              }
            } else {
              anyUnfinished = true;
            }
          }
          if (anyUnfinished) {
            unfinished.add(entry.exercise.name);
          } else {
            resolved++;
          }
        case WodCircuit(:final rounds, :final exercises):
          for (int exIdx = 0; exIdx < exercises.length; exIdx++) {
            total++;
            final entry = exercises[exIdx];
            final isTimed = entry.exercise.isTimedMode;
            final sets =
                setData[entry.templateExercise.id] ?? const <SetData>[];
            if (itemSkipped) {
              skipped++;
              resolved++;
              continue;
            }
            bool anyUnfinished = false;
            for (int round = 0; round < rounds; round++) {
              if (circuitSlotLogged(itemIdx, round, exIdx)) {
                if (round < sets.length && hasValue(sets[round], isTimed)) {
                  setsLogged++;
                }
              } else {
                anyUnfinished = true;
              }
            }
            if (anyUnfinished) {
              unfinished.add(entry.exercise.name);
            } else {
              resolved++;
            }
          }
      }
    }

    return SessionCompletionSummary(
      totalExercises: total,
      resolvedExercises: resolved,
      skippedExercises: skipped,
      setsLogged: setsLogged,
      unfinishedExercises: unfinished,
    );
  }

  /// The set rows to store for this session: every logged, non-skipped set.
  Iterable<WorkoutSetsCompanion> completedSetRows(int sessionId) sync* {
    for (final si in items) {
      if (si.skipped) continue;
      final entries = switch (si.wodItem) {
        StandaloneWodExercise(:final entry) => [(entry, si.skippedSets)],
        WodCircuit(:final exercises) =>
          exercises.map((e) => (e, <int>{})).toList(),
      };
      for (final (entry, skippedSets) in entries) {
        final exerciseId = entry.templateExercise.exerciseId;
        final isTimed = entry.exercise.isTimedMode;
        final isWeighted = entry.exercise.isWeightedReps;
        final sets = setData[entry.templateExercise.id] ?? [];
        for (int i = 0; i < sets.length; i++) {
          if (skippedSets.contains(i)) continue;
          final s = sets[i];
          if (isTimed ? s.durationSeconds == 0 : s.reps == 0) continue;
          yield WorkoutSetsCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            setNumber: i + 1,
            reps: isTimed ? 0 : s.reps,
            weightKg: isWeighted ? s.weightKg : 0.0,
            // Dual-write for one release: rir is the source of truth, rpe is
            // derived so legacy code paths/exports still see a valid value.
            rir: Value(s.rir),
            rpe: Value(s.rir != null ? rpeFromRir(s.rir!) : null),
            durationSeconds:
                isTimed ? Value(s.durationSeconds) : const Value.absent(),
          );
        }
      }
    }
  }
  // ── Ready ────────────────────────────────────────────────────────────────
  //
  // The rules behind the Ready stage (spec 2026-12-05 §3). The screen feeds
  // their results to the Ready view; none of them changes the session.

  /// Every exercise slot that is not skipped, in plan order; a circuit gives
  /// each of its exercises.
  Iterable<WodExerciseEntry> get plannedEntries sync* {
    for (final si in items) {
      if (si.skipped) continue;
      switch (si.wodItem) {
        case StandaloneWodExercise(:final entry):
          yield entry;
        case WodCircuit(:final exercises):
          yield* exercises;
      }
    }
  }

  /// The focus line for suggestions of [types], one per exercise (spec §3
  /// table, first match wins). Null for a workout with no exercises.
  static String? focusLine(List<SuggestionType> types) {
    if (types.isEmpty) return null;
    final m = types.length;
    if (types.every((t) => t == SuggestionType.noHistory)) {
      return 'First run. Find your working weights.';
    }
    final heavier = types.where((t) => t == SuggestionType.increase).length;
    if (heavier > 0) return 'Add weight on $heavier of $m lifts today';
    final moreReps =
        types.where((t) => t == SuggestionType.increaseReps).length;
    if (moreReps > 0) return 'Add reps on $moreReps of $m lifts today';
    if (types.contains(SuggestionType.decrease)) {
      return 'Lighter today. Own every rep.';
    }
    return 'Match last time, cleaner.';
  }

  /// [focusLine] for this workout's exercises.
  String? get readyFocusLine =>
      focusLine([for (final e in plannedEntries) e.suggestion.type]);

  /// The change a Ready row shows for an exercise (spec §3): today's first
  /// set ([today]) against the last session's first set ([last]), in the
  /// unit the suggestion moves. "New" for no history, "Same" for maintain.
  ///
  /// A weighted exercise shows kg for [SuggestionType.increase] and
  /// [SuggestionType.decrease] and reps for [SuggestionType.increaseReps];
  /// a bodyweight one shows reps; a timed one seconds. When the values do
  /// not show the change (missing, equal, or moved the other way, e.g. an
  /// increase whose new weight is not set yet) it says so in words: "Add
  /// weight", "Add reps", "Add time", "Lighter", "Fewer reps", "Shorter".
  static ReadyMarker changeMarker({
    required ExerciseTrackingMode mode,
    required SuggestionType type,
    SetData? last,
    SetData? today,
  }) {
    switch (type) {
      case SuggestionType.noHistory:
        return const ReadyMarker('New', ReadyMarkerTone.muted);
      case SuggestionType.maintain:
        return const ReadyMarker('Same', ReadyMarkerTone.muted);
      case SuggestionType.increase:
      case SuggestionType.increaseReps:
      case SuggestionType.decrease:
        break;
    }
    final up = type != SuggestionType.decrease;
    final tone = up ? ReadyMarkerTone.accent : ReadyMarkerTone.muted;
    final byReps = mode == ExerciseTrackingMode.bodyweightReps ||
        (mode == ExerciseTrackingMode.weightedReps &&
            type == SuggestionType.increaseReps);

    String? delta;
    if (last != null && today != null) {
      if (mode == ExerciseTrackingMode.timed) {
        delta = _signed(today.durationSeconds - last.durationSeconds, up,
            (v) => '${fmtW(v)} s');
      } else if (byReps) {
        delta = _signed(today.reps - last.reps, up,
            (v) => v == 1 ? '1 rep' : '${fmtW(v)} reps');
      } else {
        final kg = ((today.weightKg - last.weightKg) * 100).round() / 100;
        delta = _signed(kg, up, (v) => '${fmtW(v)} kg');
      }
    }
    if (delta != null) return ReadyMarker(delta, tone);

    final words = switch (mode) {
      ExerciseTrackingMode.timed => up ? 'Add time' : 'Shorter',
      _ when byReps => up ? 'Add reps' : 'Fewer reps',
      _ => up ? 'Add weight' : 'Lighter',
    };
    return ReadyMarker(words, tone);
  }

  /// "+2.5 kg" / "−1 rep" for a change [d] in the direction [up]; null when
  /// [d] is zero or goes the other way.
  static String? _signed(num d, bool up, String Function(double) unit) {
    if (d == 0 || (d > 0) != up) return null;
    return '${d > 0 ? '+' : '−'}${unit(d.abs().toDouble())}';
  }

  /// [changeMarker] for [entry], with today's first set taken from this
  /// session's values. [lastFirstSet] is the last session's first set.
  ReadyMarker markerFor(WodExerciseEntry entry, {SetData? lastFirstSet}) {
    final sets = setData[entry.templateExercise.id];
    return changeMarker(
      mode: entry.exercise.mode,
      type: entry.suggestion.type,
      last: lastFirstSet,
      today: sets == null || sets.isEmpty ? null : sets.first,
    );
  }

  /// A Ready row's line under the name: "3 × 8–12 · 82.5 kg" (sets, rep
  /// range or hold time, and the first set's load when it has one). [sets]
  /// overrides the planned sets, e.g. with a circuit's rounds.
  static String exerciseSummary(
    WodExerciseEntry entry, {
    int? sets,
    SetData? first,
  }) {
    final te = entry.templateExercise;
    final lo = te.repRangeMin;
    final hi = te.repRangeMax;
    final String? range;
    if (entry.exercise.isTimedMode) {
      range = lo <= 0
          ? null
          : hi > lo
              ? '${fmtSec(lo)}–${fmtSec(hi)}'
              : fmtSec(lo);
    } else {
      range = lo <= 0 && hi <= 0
          ? null
          : hi > lo
              ? '$lo–$hi'
              : '${max(lo, hi)}';
    }
    final n = sets ?? te.targetSets;
    final load = entry.exercise.isWeightedReps &&
            first != null &&
            first.weightKg > 0
        ? '${fmtW(first.weightKg)} kg'
        : null;
    return [
      range == null ? '$n ${n == 1 ? 'set' : 'sets'}' : '$n × $range',
      ?load,
    ].join(' · ');
  }

  /// [exerciseSummary] for [entry], with its first set from this session.
  String readySummary(WodExerciseEntry entry, {int? sets}) {
    final values = setData[entry.templateExercise.id];
    return exerciseSummary(
      entry,
      sets: sets,
      first: values == null || values.isEmpty ? null : values.first,
    );
  }

  /// A set's values as Ready shows them: "50 kg × 8", "12 reps", "0:45";
  /// null when the set has none yet.
  static String? setValues(ExerciseTrackingMode mode, SetData? d) {
    if (d == null) return null;
    return switch (mode) {
      ExerciseTrackingMode.weightedReps =>
        d.reps > 0 ? '${fmtW(d.weightKg)} kg × ${d.reps}' : null,
      ExerciseTrackingMode.bodyweightReps =>
        d.reps > 0 ? '${d.reps} reps' : null,
      ExerciseTrackingMode.timed =>
        d.durationSeconds > 0 ? fmtSec(d.durationSeconds) : null,
    };
  }

  /// The line under Start: "First: Overhead Press · 50 kg × 8" (the values
  /// left out when the set has none). Null when there is nothing to do.
  String? get readyFirstLine {
    final next = upcomingSet;
    if (next == null) return null;
    final values = setValues(next.entry.exercise.mode, next.values);
    return [
      'First: ${next.entry.exercise.name}',
      ?values,
    ].join(' · ');
  }

  /// The line under Resume: "Incline DB Bench Press · set 1 of 3" ("round"
  /// in a circuit). Null when nothing is left to do.
  String? get resumeLine {
    final next = upcomingSet;
    if (next == null) return null;
    final unit = next.circuitExerciseIdx == null ? 'set' : 'round';
    return '${next.entry.exercise.name} · $unit ${next.setNumber} of '
        '${next.totalSets}';
  }

  /// "Minutes, about" (spec §3): for every set that is not skipped,
  /// [kEstimatedSecondsPerSet] of work (a timed set: its target), plus the
  /// rest that follows it and the set-up at every exercise change, by the
  /// same rules as [advanceAfterDoneSet]; rounded by [roundEstimate].
  /// [defaultRestSeconds] and [setupSeconds] are the workout's.
  int estimateMinutes({
    required int defaultRestSeconds,
    int setupSeconds = 0,
  }) {
    // Walk a copy, so the real cursors don't move.
    final walk = ActiveSessionController();
    for (final si in items) {
      walk.items.add(SessionItem(
        id: si.id,
        wodItem: si.wodItem,
        skipped: si.skipped,
        isAdHoc: si.isAdHoc,
      )..skippedSets.addAll(si.skippedSets));
    }
    final first = walk._nextUnskippedItem(0);
    if (first >= walk.items.length) return roundEstimate(0);
    walk.activateItemAt(first);

    var seconds = 0;
    // Each pass logs one set; the bound only guards against a malformed plan.
    for (var guard = 0; guard < 10000; guard++) {
      final item = walk.items[walk.currentItemIdx];
      final setIdx = walk.currentSetIdx;
      final skipped =
          item.wodItem is StandaloneWodExercise && item.skippedSets.contains(setIdx);
      if (!skipped && _totalSets(item) > 0) {
        final entry = walk.currentEntry;
        seconds += entry.exercise.isTimedMode
            ? _targetSeconds(entry, setIdx)
            : kEstimatedSecondsPerSet;
      }
      final outcome = walk.advanceAfterDoneSet(
        defaultRestSeconds: defaultRestSeconds,
        setupSeconds: setupSeconds,
      );
      seconds += outcome.restStageSeconds + outcome.setupSeconds;
      if (outcome.workoutDone) break;
    }
    return roundEstimate(seconds);
  }

  /// A timed set's target: its prefilled time, else the low end of the range.
  int _targetSeconds(WodExerciseEntry entry, int setIdx) {
    final sets = setData[entry.templateExercise.id];
    final planned = sets != null && setIdx < sets.length
        ? sets[setIdx].durationSeconds
        : 0;
    if (planned > 0) return planned;
    return max(0, entry.templateExercise.repRangeMin);
  }

  /// [seconds] in minutes, rounded to the nearest 5 and never below 5.
  static int roundEstimate(int seconds) =>
      max(5, (seconds / 60 / 5).round() * 5);
}
