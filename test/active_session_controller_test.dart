import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/next_wod_result.dart';
import 'package:workout_tracker/models/weight_suggestion.dart';
import 'package:workout_tracker/models/wod_item.dart';
import 'package:workout_tracker/screens/log/active_session_controller.dart';
import 'package:workout_tracker/screens/log/models/session_models.dart';

/// #44: the active session's rules, tested without a widget tree.
void main() {
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  var nextTe = 1;

  WodExerciseEntry entry(
    int exerciseId, {
    int sets = 3,
    bool timed = false,
    int? groupId,
  }) {
    final teId = nextTe++;
    return WodExerciseEntry(
      templateExercise: WodTemplateExercise(
        id: teId,
        wodTemplateId: 1,
        exerciseId: exerciseId,
        sortOrder: teId,
        groupId: groupId,
        targetSets: sets,
        repRangeMin: timed ? 30 : 6,
        repRangeMax: timed ? 60 : 10,
        restSeconds: null,
        restBetweenSetsSeconds: null,
        syncId: 'te-$teId',
        updatedAt: epoch,
      ),
      exercise: Exercise(
        id: exerciseId,
        name: 'Exercise $exerciseId',
        category: 'Strength',
        isTimed: timed,
        trackingMode: timed ? 'timed' : 'weighted_reps',
        muscleNeedsReview: false,
        archived: false,
        deprecated: false,
        syncId: 'ex-$exerciseId',
        updatedAt: epoch,
      ),
      suggestion: WeightSuggestion.noHistory,
    );
  }

  StandaloneWodExercise standalone(int exerciseId,
          {int sets = 3, int? rest}) =>
      StandaloneWodExercise(
        entry: entry(exerciseId, sets: sets),
        restSeconds: rest,
      );

  WodCircuit circuit(List<int> exerciseIds,
          {int rounds = 2, int betweenExercises = 0, int betweenRounds = 60}) =>
      WodCircuit(
        groupId: 9,
        name: 'Finisher',
        rounds: rounds,
        restBetweenExercisesSeconds: betweenExercises,
        restBetweenRoundsSeconds: betweenRounds,
        exercises: [for (final id in exerciseIds) entry(id, sets: rounds)],
      );

  NextWodResult result(List<WodItem> items) => NextWodResult(
        wodTemplate: WodTemplate(
          id: 1,
          wodNumber: 1,
          name: 'Lower A',
          restSeconds: 90,
          setupSeconds: 60,
          isArchived: false,
          sortOrder: 0,
          syncId: 'wod-1',
          updatedAt: epoch,
        ),
        items: items,
      );

  /// A controller for [items], with every slot holding [sets] blank sets.
  ActiveSessionController controllerFor(List<WodItem> items) {
    final c = ActiveSessionController()..addPlannedItems(result(items));
    for (final si in c.items) {
      final entries = switch (si.wodItem) {
        StandaloneWodExercise(:final entry) => [entry],
        WodCircuit(:final exercises) => exercises,
      };
      for (final e in entries) {
        c.setData[e.templateExercise.id] = List.generate(
          e.templateExercise.targetSets,
          (_) => SetData(weightKg: 0, reps: 0),
        );
      }
    }
    return c;
  }

  int slot(ActiveSessionController c, int itemIdx, [int exIdx = 0]) =>
      switch (c.items[itemIdx].wodItem) {
        StandaloneWodExercise(:final entry) => entry.templateExercise.id,
        WodCircuit(:final exercises) => exercises[exIdx].templateExercise.id,
      };

  group('completion', () {
    test('is index-based: before the cursor or skipped is completed', () {
      final c = controllerFor([standalone(1), standalone(2), standalone(3)]);
      c.currentItemIdx = 1;
      c.items[2].skipped = true;

      expect([for (var i = 0; i < 3; i++) c.cardStateFor(i)], [
        CardState.completed,
        CardState.active,
        CardState.completed,
      ]);
    });
  });

  group('done set', () {
    test('walks the sets, then moves to the next item with its rest', () {
      final c = controllerFor([standalone(1, sets: 2, rest: 120), standalone(2)]);

      var outcome = c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect((c.currentItemIdx, c.currentSetIdx), (0, 1));
      expect((outcome.startRest, outcome.restSeconds), (true, 120));

      outcome = c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect((c.currentItemIdx, c.currentSetIdx), (1, 0));
      expect(outcome.startRest, isTrue);
    });

    test('skips skipped sets when advancing', () {
      final c = controllerFor([standalone(1, sets: 3)]);
      c.items[0].skippedSets.add(1);
      c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect(c.currentSetIdx, 2);
    });

    test('the last set of the last item ends the workout without rest', () {
      final c = controllerFor([standalone(1, sets: 1)]);
      final outcome = c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect(outcome.startRest, isFalse);
      expect(outcome.autoStartNext, isFalse);
      expect(c.allExercisesDone, isTrue);
      expect(c.standaloneSetLogged(0, 0), isTrue);
    });

    test('a circuit goes exercise by exercise, then round by round', () {
      final c = controllerFor([
        circuit([1, 2], rounds: 2, betweenExercises: 0, betweenRounds: 60),
        standalone(3),
      ]);

      var outcome = c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect((c.currentSetIdx, c.circuitExerciseIdx), (0, 1));
      // No rest between exercises: the next one starts on its own.
      expect((outcome.startRest, outcome.autoStartNext), (false, true));

      outcome = c.advanceAfterDoneSet(defaultRestSeconds: 90);
      expect((c.currentSetIdx, c.circuitExerciseIdx), (1, 0));
      expect((outcome.startRest, outcome.restSeconds), (true, 60));
      expect(c.circuitSlotLogged(0, 0, 1), isTrue);
      expect(c.circuitSlotLogged(0, 1, 0), isFalse);
    });
  });

  group('reorder', () {
    test('never moves a completed item', () {
      final c = controllerFor([standalone(1), standalone(2), standalone(3)]);
      c.currentItemIdx = 1;
      final r = c.reorder(0, 3);
      expect(r.moved, isFalse);
      expect(c.items.map((i) => i.id), [0, 1, 2]);
    });

    test('a drop into the completed region lands in the active slot', () {
      final c = controllerFor([standalone(1), standalone(2), standalone(3)]);
      c.currentItemIdx = 1;
      c.currentSetIdx = 2;

      final r = c.reorder(2, 0);

      expect(r, (moved: true, activeItemChanged: true));
      expect(c.items.map((i) => i.id), [0, 2, 1]);
      expect(c.currentItemIdx, 1, reason: 'the completed region is fixed');
      expect(c.cardStateFor(0), CardState.completed);
      // The displaced item keeps its progress for when it's active again.
      expect(c.items[2].savedSetIdx, 2);
      expect(c.currentSetIdx, 0);
    });
  });

  group('skip', () {
    test('skipping the current set moves past it', () {
      final c = controllerFor([standalone(1, sets: 3)]);
      c.skipSet(0, 0);
      expect(c.currentSetIdx, 1);
      expect(c.items[0].skippedSets, {0});
    });

    test('skipping the active exercise moves to the next unskipped one', () {
      final c = controllerFor([standalone(1), standalone(2), standalone(3)]);
      c.items[1].skipped = true;
      c.skipExercise(0);
      expect(c.currentItemIdx, 2);
    });
  });

  group('save and resume', () {
    test('round-trips values, RIR, cursors and skip state', () {
      final items = [standalone(1, sets: 2), circuit([2, 3])];
      final c = controllerFor(items);
      c.updateSet(slot(c, 0), 0, SetData(weightKg: 100, reps: 5, rir: 2));
      c.advanceAfterDoneSet(defaultRestSeconds: 90);
      c.items[0].skippedSets.add(1);
      c.items[1].skipped = true;

      final saved = c.toProgress(savedAtMs: 1);
      final resumed = controllerFor(items)..applyProgress(saved);

      expect(resumed.currentItemIdx, c.currentItemIdx);
      expect(resumed.currentSetIdx, c.currentSetIdx);
      final s = resumed.setData[slot(resumed, 0)]![0];
      expect((s.weightKg, s.reps, s.rir), (100.0, 5, 2.0));
      expect(resumed.items[0].skippedSets, {1});
      expect(resumed.items[1].skipped, isTrue);
    });
  });

  group('finish', () {
    test('stores only logged, unskipped sets, with timed values mapped', () {
      final c = controllerFor([standalone(1, sets: 3)]);
      c.items.add(SessionItem(
        id: c.newItemId(),
        wodItem: StandaloneWodExercise(entry: entry(2, sets: 1, timed: true)),
      ));
      final timedSlot = slot(c, 1);
      c.setData[timedSlot] = [
        SetData(weightKg: 20, reps: 9, durationSeconds: 45),
      ];
      final s0 = slot(c, 0);
      c.updateSet(s0, 0, SetData(weightKg: 100, reps: 5, rir: 1));
      c.setData[s0]![1] = SetData(weightKg: 100, reps: 5);
      c.items[0].skippedSets.add(1);

      final rows = c.completedSetRows(7).toList();

      expect(rows.map((r) => (r.exerciseId.value, r.setNumber.value)),
          [(1, 1), (2, 1)]);
      expect(rows[0].rpe, const Value<double?>(9.0));
      expect((rows[1].reps.value, rows[1].weightKg.value), (0, 0.0));
      expect(rows[1].durationSeconds, const Value<int?>(45));
      expect(rows.every((r) => r.sessionId.value == 7), isTrue);
    });

    test('the summary counts resolved, skipped and unfinished exercises', () {
      final c = controllerFor([standalone(1, sets: 2), standalone(2)]);
      c.items[1].skipped = true;
      c.updateSet(slot(c, 0), 0, SetData(weightKg: 60, reps: 8));
      c.advanceAfterDoneSet(defaultRestSeconds: 90);

      var summary = c.completionSummary();
      expect(summary.unfinishedExercises, ['Exercise 1']);
      expect((summary.totalExercises, summary.skippedExercises), (2, 1));
      expect(summary.setsLogged, 1);

      c.skipSet(0, 1);
      summary = c.completionSummary();
      expect(summary.isComplete, isTrue);
      expect(summary.resolvedExercises, 2);
    });
  });

  test('changing the current weight carries to later sets with the old one',
      () {
    final c = controllerFor([standalone(1, sets: 3)]);
    final s = slot(c, 0);
    c.setData[s] = [
      SetData(weightKg: 80, reps: 5),
      SetData(weightKg: 80, reps: 5),
      SetData(weightKg: 70, reps: 8),
    ];
    c.updateSet(s, 0, SetData(weightKg: 85, reps: 5));
    expect(c.setData[s]!.map((d) => d.weightKg), [85, 85, 70]);
  });
}
