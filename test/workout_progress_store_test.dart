import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/models/workout_progress.dart';
import 'package:workout_tracker/services/workout_progress_store.dart';

/// #45: the saved in-progress workout has one typed, versioned owner.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const progress = WorkoutProgress(
    itemIdx: 1,
    setIdx: 2,
    circuitExIdx: 0,
    sets: {
      7: [
        SavedSet(weightKg: 100, reps: 5),
        SavedSet(weightKg: 102.5, reps: 4, rir: 1.5),
      ],
      9: [SavedSet(weightKg: 0, reps: 0, durationSeconds: 45)],
    },
    items: [
      SavedItem.standalone(
        exerciseId: 7,
        skippedSets: [2],
        slots: [SavedSlot(templateExerciseId: 70, exerciseId: 7)],
      ),
      SavedItem.circuit(
        groupId: 3,
        skipped: true,
        slots: [
          SavedSlot(templateExerciseId: 90, exerciseId: 9),
          SavedSlot(templateExerciseId: -1, exerciseId: 7),
        ],
      ),
    ],
    savedAtMs: 1764800000000,
  );

  test('save then load round-trips every field', () async {
    await WorkoutProgressStore.save(42, progress);

    expect(await WorkoutProgressStore.has(42), isTrue);
    final loaded = (await WorkoutProgressStore.load(42))!;
    expect(loaded.version, WorkoutProgress.currentVersion);
    expect(loaded.itemIdx, 1);
    expect(loaded.setIdx, 2);
    expect(loaded.sets[7]!.map((s) => (s.weightKg, s.reps)),
        [(100.0, 5), (102.5, 4)]);
    expect(loaded.sets[9]!.single.durationSeconds, 45);
    expect(loaded.sets[7]!.map((s) => s.rir), [null, 1.5]);
    expect(loaded.items[0].type, 'standalone');
    expect(loaded.items[0].exerciseId, 7);
    expect(loaded.items[0].skippedSets, [2]);
    expect(loaded.items[1].type, 'circuit');
    expect(loaded.items[1].groupId, 3);
    expect(loaded.items[1].skipped, isTrue);
    expect(
      loaded.items[1].slots.map((s) => (s.templateExerciseId, s.exerciseId)),
      [(90, 9), (-1, 7)],
    );
    expect(loaded.items[0].slots.single.templateExerciseId, 70);
    expect(loaded.savedAtMs, 1764800000000);
  });

  test('writes a version field and the key the rest of the app used', () async {
    await WorkoutProgressStore.save(42, progress);
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonDecode(prefs.getString('workout_progress_42')!) as Map;
    expect(raw['v'], WorkoutProgress.currentVersion);
  });

  test('loads progress saved before the store existed (no version)', () async {
    SharedPreferences.setMockInitialValues({
      'workout_progress_5': jsonEncode({
        'itemIdx': 0,
        'setIdx': 1,
        'circuitExIdx': 0,
        'sets': {
          '7': [
            {'w': 60, 'r': 8, 'd': 0},
          ],
        },
        'items': [
          {
            'type': 'standalone',
            'exerciseId': 7,
            'isAdHoc': false,
            'skipped': false,
            'skippedSets': [],
          },
        ],
        'savedAt': 1764800000000,
      }),
    });

    final loaded = (await WorkoutProgressStore.load(5))!;
    expect(loaded.version, 1);
    expect(loaded.items.single.slots, isEmpty);
    expect(loaded.setIdx, 1);
    expect(loaded.sets[7]!.single.weightKg, 60.0);
    expect(loaded.sets[7]!.single.rir, isNull);
    expect(loaded.items.single.exerciseId, 7);
  });

  test('an old blob without a stage loads with none', () async {
    SharedPreferences.setMockInitialValues({
      'workout_progress_6': jsonEncode({
        'v': 2,
        'itemIdx': 1,
        'setIdx': 0,
        'circuitExIdx': 0,
        'sets': {},
        'items': [],
        'savedAt': 1764800000000,
      }),
    });

    final loaded = (await WorkoutProgressStore.load(6))!;
    expect(loaded.itemIdx, 1);
    expect(loaded.stage, isNull);
    expect(loaded.stageEndsAtMs, isNull);
  });

  test('the stage and its end time round-trip', () async {
    const withStage = WorkoutProgress(
      itemIdx: 0,
      setIdx: 1,
      circuitExIdx: 0,
      sets: {},
      items: [],
      savedAtMs: 1764800000000,
      stage: 'setUp',
      stageEndsAtMs: 1764800060000,
    );
    await WorkoutProgressStore.save(42, withStage);

    final loaded = (await WorkoutProgressStore.load(42))!;
    expect(loaded.stage, 'setUp');
    expect(loaded.stageEndsAtMs, 1764800060000);
    expect(loaded.setIdx, 1);

    // A blob without a stage writes no stage keys, so older builds see the
    // exact format they wrote.
    await WorkoutProgressStore.save(43, progress);
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonDecode(prefs.getString('workout_progress_43')!) as Map;
    expect(raw.containsKey('stage'), isFalse);
    expect(raw.containsKey('stageEndsAt'), isFalse);
  });

  test('clear removes the progress', () async {
    await WorkoutProgressStore.save(42, progress);
    await WorkoutProgressStore.clear(42);
    expect(await WorkoutProgressStore.has(42), isFalse);
    expect(await WorkoutProgressStore.load(42), isNull);
  });

  test('unreadable progress loads as none and is discarded', () async {
    SharedPreferences.setMockInitialValues({'workout_progress_8': '[1, 2]'});
    expect(await WorkoutProgressStore.load(8), isNull);
    expect(await WorkoutProgressStore.has(8), isFalse);
  });

  test('an old blob without a start time loads with none', () async {
    SharedPreferences.setMockInitialValues({
      'workout_progress_6': jsonEncode({
        'v': 2,
        'itemIdx': 0,
        'setIdx': 2,
        'circuitExIdx': 0,
        'sets': {},
        'items': [],
        'savedAt': 1764800000000,
        'stage': 'rest',
        'stageEndsAt': 1764800090000,
      }),
    });

    final loaded = (await WorkoutProgressStore.load(6))!;
    expect(loaded.setIdx, 2);
    expect(loaded.stage, 'rest');
    expect(loaded.startedAtMs, isNull);
  });

  test('the start time round-trips and is kept across saves', () async {
    const started = WorkoutProgress(
      itemIdx: 0,
      setIdx: 1,
      circuitExIdx: 0,
      sets: {},
      items: [],
      savedAtMs: 1764800000000,
      startedAtMs: 1764799000000,
    );
    await WorkoutProgressStore.save(42, started);
    final loaded = (await WorkoutProgressStore.load(42))!;
    expect(loaded.startedAtMs, 1764799000000);

    // Saving what was loaded keeps it.
    await WorkoutProgressStore.save(42, loaded);
    expect((await WorkoutProgressStore.load(42))!.startedAtMs, 1764799000000);

    // Without one, no key is written: older builds see their own format.
    await WorkoutProgressStore.save(43, progress);
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonDecode(prefs.getString('workout_progress_43')!) as Map;
    expect(raw.containsKey('startedAt'), isFalse);
  });
}
