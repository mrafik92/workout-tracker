import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/next_wod_result.dart';
import 'package:workout_tracker/models/weight_suggestion.dart';
import 'package:workout_tracker/models/wod_item.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/log/active_session_screen.dart';
import 'package:workout_tracker/screens/log/widgets/resume_prompt_overlay.dart';
import 'package:workout_tracker/screens/log/widgets/circuit_strip.dart';
import 'package:workout_tracker/screens/log/widgets/countdown_overlay.dart';
import 'package:workout_tracker/screens/log/widgets/hold_view.dart';
import 'package:workout_tracker/screens/log/widgets/lift_view.dart';
import 'package:workout_tracker/screens/log/widgets/rest_view.dart';
import 'package:workout_tracker/screens/log/widgets/rir_row.dart';
import 'package:workout_tracker/screens/log/widgets/set_up_view.dart';
import 'package:workout_tracker/services/screen_wake_lock.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    FlutterLocalNotificationsPlatform.instance =
        _FakeFlutterLocalNotificationsPlatform();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // ── The stage loop (session spec §3) ──────────────────────────────────────
  //
  // The stored rows below were captured from the pre-loop screen (the card
  // list, its check buttons and RIR sheet) on the base commit with the same
  // workouts, so these tests hold the loop to what the old flow stored.

  testWidgets(
    'a weighted workout logs with one tap per set and stores what the old flow stored',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        restSeconds: 60,
        configure: (builder) async {
          final squat = await builder.addStandalone(
            'Back Squat',
            sets: 2,
            restSeconds: null,
          );
          final bench = await builder.addStandalone(
            'Bench Press',
            restSeconds: null,
          );
          await builder.addHistory({
            squat.exercise.id: [(80, 8, 0), (80, 8, 0)],
            bench.exercise.id: [(60, 10, 0)],
          });
          return null;
        },
      );

      expect(find.byType(LiftView), findsOneWidget);
      expect(find.text('Back Squat'), findsOneWidget);
      expect(find.text('Set 1 of 2'), findsOneWidget);
      expect(find.text('Log 80 kg × 8'), findsOneWidget);
      expect(find.text('Last time 80 kg × 8'), findsOneWidget);
      expect(_flood(tester), isNull);

      // Set 1: Done, then the rest; RIR 2 from the rest's row.
      await _tapDone(tester);
      expect(find.byType(RestView), findsWidgets);
      expect(_flood(tester), FloodColors.rest);
      expect(find.text('Set 1 logged · 80 kg × 8').first, findsOneWidget);
      expect(find.text('Next · set 2 of 2').first, findsOneWidget);
      await _pickRir(tester, '2');
      expect(_rirSelected(tester), 2);
      // The rest moves on by itself at zero.
      await _waitSeconds(tester, 60);
      expect(find.byType(RestView), findsNothing);
      expect(find.text('Set 2 of 2'), findsOneWidget);

      // Set 2: Done, no RIR; then the rest, the set-up after it, and
      // Bench Press.
      await _tapDone(tester);
      expect(
        find.text('Next up · 1:00 to set up after this rest').first,
        findsOneWidget,
      );
      expect(find.text('Skip to set-up').first, findsOneWidget);
      expect(find.text('Bench Press').first, findsOneWidget);
      await _waitSeconds(tester, 60);
      expect(find.byType(SetUpView), findsWidgets);
      expect(_flood(tester), FloodColors.setUp);
      await _waitSeconds(tester, 60);
      expect(find.byType(SetUpView), findsNothing);
      expect(find.text('Bench Press'), findsOneWidget);

      // The last set: no rest; RIR 1 on the save view.
      await _tapDone(tester);
      expect(find.byType(RestView), findsNothing);
      expect(find.text('All sets logged'), findsOneWidget);
      await _pickRir(tester, '1');

      await tester.tap(find.text('Save workout'));
      await tester.pumpAndSettle();
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);

      expect(await _storedSession(harness.db), 'QA Workout 100 1');
      expect(await _storedRows(harness.db), [
        '1 1 80.0 8 null 2.0 8.0',
        '1 2 80.0 8 null null null',
        '2 1 60.0 10 null 1.0 9.0',
      ]);
    },
  );

  testWidgets(
    'a new best turns the rest to the best flood, plays no overlay and waits for nothing',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 90,
        configure: (builder) async {
          final squat = await builder.addStandalone(
            'Back Squat',
            sets: 2,
            restSeconds: null,
          );
          await builder.addHistory({
            squat.exercise.id: [(80, 8, 0), (80, 8, 0)],
          });
          return null;
        },
      );

      // 80 → 82.5 kg with the weight stepper's plus.
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pump();
      expect(find.text('Log 82.5 kg × 8'), findsOneWidget);

      await _tapDone(tester);
      expect(_flood(tester), FloodColors.best);
      expect(find.text('New best · 82.5 kg × 8').first, findsOneWidget);
      expect(find.text('Beats 80 kg × 8').first, findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PrOverlay'),
        findsNothing,
      );
      // The carried weight is the next set's load.
      expect(find.text('82.5 kg × 8').first, findsOneWidget);

      // Start set 2 ends the rest at once.
      await tester.tap(find.text('Start set 2').first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(RestView), findsNothing);
      expect(find.text('Set 2 of 2'), findsOneWidget);
    },
  );

  testWidgets(
    'a timed set holds to its target and stores what the old flow stored',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone(
            'Plank',
            mode: 'timed',
            repRangeMin: 30,
            repRangeMax: 45,
          );
          return null;
        },
      );

      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Hold 0:30'), findsOneWidget);

      // One tap: Start. The hold stops itself at the target.
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.byType(HoldView), findsWidgets);
      expect(_flood(tester), FloodColors.hold);
      await _waitSeconds(tester, 10);
      expect(find.text('0:10').first, findsOneWidget);
      await _waitSeconds(tester, 20);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.byType(HoldView), findsNothing);
      expect(find.text('All sets logged'), findsOneWidget);

      await tester.tap(find.text('Save workout'));
      await tester.pumpAndSettle();
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);
      expect(await _storedRows(harness.db), ['1 1 0.0 0 30 null null']);
    },
  );

  testWidgets(
    'Stop ends a hold early and a first hold rests on the best flood',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 30,
        configure: (builder) async {
          await builder.addStandalone(
            'Plank',
            mode: 'timed',
            sets: 2,
            repRangeMin: 45,
            repRangeMax: 60,
            restSeconds: null,
          );
          return null;
        },
      );

      await tester.tap(find.text('Start'));
      await tester.pump();
      await _waitSeconds(tester, 12);
      // The whole surface is the Stop button.
      await tester.tapAt(tester.getCenter(find.byType(HoldView).first));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();

      expect(find.byType(RestView), findsWidgets);
      expect(_flood(tester), FloodColors.best);
      expect(find.text('New best · 0:12').first, findsOneWidget);
      // Timed sets are not asked for RIR.
      expect(find.byType(RirRow), findsNothing);
    },
  );

  testWidgets(
    'a circuit logs with one tap per round and stores what the old flow stored',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit(
            'Finisher',
            ['Push-Ups', 'Hollow Hold'],
            rounds: 2,
            repRangeMin: 10,
            repRangeMax: 14,
            timedExerciseNames: {'Hollow Hold'},
            repRangeMinByName: {'Hollow Hold': 20},
          );
          await builder.addHistory({
            circuit.exercises[0].exercise.id: [(20, 12, 0), (20, 11, 0)],
          });
          return null;
        },
      );

      for (var round = 1; round <= 2; round++) {
        expect(find.text('Push-Ups'), findsWidgets);
        expect(find.text('Round $round of 2'), findsOneWidget);
        expect(find.byType(CircuitStrip), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(CircuitStrip),
            matching: find.text('Now'),
          ),
          findsOneWidget,
        );
        // One tap: Done on the weighted station.
        await _tapDone(tester);
        // A station change sets up for 15 s (no rest between stations), and
        // no 3-2-1 countdown: the timed station starts itself when the
        // set-up ends and stops at its target.
        expect(find.byType(SetUpView), findsWidgets);
        expect(find.byType(CountdownOverlay), findsNothing);
        await _waitSeconds(tester, 15);
        expect(find.byType(CountdownOverlay), findsNothing);
        expect(find.byType(HoldView), findsWidgets);
        await _waitSeconds(tester, 20);
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpAndSettle();
      expect(find.text('All sets logged'), findsOneWidget);

      await tester.tap(find.text('Save workout'));
      await tester.pumpAndSettle();
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);
      expect(await _storedRows(harness.db), [
        '1 1 20.0 12 null null null',
        '1 2 20.0 11 null null null',
        '2 1 0.0 0 20 null null',
        '2 2 0.0 0 20 null null',
      ]);
    },
  );

  testWidgets(
    'a double tap on Done logs one set when no rest follows',
    (tester) async {
      // Regression: without a rest, Lift follows Lift at once, so the
      // second tap of a double tap landed on the next set's Done.
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 3);
          return null;
        },
      );
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Set 2 of 3'), findsOneWidget);

      // A later, deliberate tap logs the next set.
      await _tapDone(tester);
      expect(find.text('Set 3 of 3'), findsOneWidget);
    },
  );

  testWidgets(
    'rest: -15 and +15 move the countdown and the level drains from full',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 60,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2, restSeconds: null);
          return null;
        },
      );
      await _tapDone(tester);
      expect(find.text('1:00').first, findsOneWidget);
      expect(_level(tester), closeTo(1, 0.01));

      await tester.tap(find.text('−15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('0:45').first, findsOneWidget);
      await tester.tap(find.text('+15').first, warnIfMissed: false);
      await tester.tap(find.text('+15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('1:15').first, findsOneWidget);
      // The rest outgrew its total: the total follows and the level is full.
      expect(find.text('of 1:15').first, findsOneWidget);
      expect(_level(tester), closeTo(1, 0.02));

      await _waitSeconds(tester, 30);
      expect(_level(tester), closeTo(45 / 75, 0.03));
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString('workout_progress_100')!) as Map;
      expect(saved['stage'], 'rest');
      expect(saved['stageEndsAt'], isA<int>());
    },
  );

  testWidgets(
    'a bodyweight lift shows reps alone and the steppers change them',
    (tester) async {
      await _pumpActiveSession(
        tester,
        size: const Size(360, 640),
        configure: (builder) async {
          await builder.addStandalone(
            'Pull-Ups',
            mode: 'bodyweight_reps',
            repRangeMin: 5,
            repRangeMax: 10,
          );
          return null;
        },
      );
      expect(find.text('Log 8 reps'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(find.text('Log 9 reps'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a rest saved with time left resumes into the rest',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 90,
        configure: (builder) async {
          final squat = await builder.addStandalone(
            'Back Squat',
            sets: 2,
            restSeconds: null,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 1,
            circuitExIdx: 0,
            sets: {
              '${squat.exercise.id}': [
                _setJson(weight: 100, reps: 5),
                _setJson(weight: 100, reps: 5),
              ],
            },
            items: [_standaloneItemJson(squat)],
            stage: 'rest',
            stageEndsAtMs: DateTime.now()
                .add(const Duration(seconds: 45))
                .millisecondsSinceEpoch,
          );
        },
      );
      expect(find.byType(RestView), findsWidgets);
      expect(find.text('Back to your rest').first, findsOneWidget);
      await _waitSeconds(tester, 46);
      expect(find.byType(RestView), findsNothing);
      expect(find.text('Set 2 of 2'), findsOneWidget);
    },
  );

  testWidgets(
    'the screen holds the wake lock in the foreground and lets it go',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat');
          return null;
        },
      );
      final lock = harness.wakeLock;
      expect(lock.held, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(lock.held, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(lock.held, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(lock.held, isFalse);
    },
  );

  testWidgets('the session uses the iron theme whatever the app theme', (
    tester,
  ) async {
    await _pumpActiveSession(
      tester,
      configure: (builder) async {
        await builder.addStandalone('Back Squat');
        return null;
      },
    );
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, FloodColors.ground.flood);
  });

  // ── Set up (session spec §3, §4 "Set up", §5 "Set-up time") ───────────────

  testWidgets(
    'a new exercise with no rest sets up at once, asks RIR there and stores what the old flow stored',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', targetRir: 2);
          final bench = await builder.addStandalone(
            'Bench Press',
            sets: 2,
            repRangeMin: 8,
            repRangeMax: 12,
            targetRir: 2,
          );
          await builder.db.exerciseNotesDao.addNote(
            bench.exercise.id,
            'Old note',
          );
          await builder.db.exerciseNotesDao.addNote(
            bench.exercise.id,
            'Bench at 30°, low rack',
          );
          await builder.addHistory({
            bench.exercise.id: [(60, 10, 0), (60, 9, 0)],
          });
          return null;
        },
      );

      await _tapDone(tester);
      expect(find.byType(RestView), findsNothing);
      expect(find.byType(SetUpView), findsWidgets);
      expect(_flood(tester), FloodColors.setUp);
      expect(_level(tester), closeTo(1, 0.02));
      expect(find.text('Bench Press').first, findsOneWidget);
      expect(
        find.text('2 sets · 8–12 reps · target RIR 2').first,
        findsOneWidget,
      );
      expect(find.text('1:00').first, findsOneWidget);
      expect(find.text('Load for set 1').first, findsOneWidget);
      expect(find.text('60 kg × 10').first, findsOneWidget);
      // The newest note of the next exercise.
      expect(find.text('Bench at 30°, low rack').first, findsOneWidget);
      expect(find.text('Old note'), findsNothing);
      // No rest came first, so Set up asks the RIR of the set just logged.
      expect(find.byType(RirRow), findsWidgets);
      await _pickRir(tester, '3');
      expect(_rirSelected(tester), 3);

      // ±15 moves the countdown; the stage and its end time are saved.
      await tester.tap(find.text('+15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('1:15').first, findsOneWidget);
      await tester.tap(find.text('−15').first, warnIfMissed: false);
      await tester.tap(find.text('−15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('0:45').first, findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getString('workout_progress_100')!) as Map;
      expect(saved['stage'], 'setUp');
      expect(saved['stageEndsAt'], isA<int>());

      // The set-up moves on to Lift at zero.
      await _waitSeconds(tester, 45);
      expect(find.byType(SetUpView), findsNothing);
      expect(_flood(tester), isNull);
      expect(find.text('Set 1 of 2 · target RIR 2'), findsOneWidget);

      // The same exercise next: no set-up between Bench Press sets.
      await _tapDone(tester);
      expect(find.byType(SetUpView), findsNothing);
      expect(find.text('Set 2 of 2 · target RIR 2'), findsOneWidget);
      await _pastDoneGuard(tester);
      await _tapDone(tester);
      expect(find.text('All sets logged'), findsOneWidget);

      await tester.tap(find.text('Save workout'));
      await tester.pumpAndSettle();
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);
      expect(await _storedRows(harness.db), [
        '1 1 0.0 8 null 3.0 7.0',
        '2 1 60.0 10 null null null',
        '2 2 60.0 9 null null null',
      ]);
    },
  );

  testWidgets(
    "I'm ready ends the set-up, but not as the second tap of a double tap on Done",
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat');
          await builder.addStandalone('Bench Press');
          return null;
        },
      );
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text("I'm ready").first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SetUpView), findsWidgets);

      await tester.tap(find.text("I'm ready").first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SetUpView), findsNothing);
      expect(find.text('Bench Press'), findsOneWidget);
      expect(find.text('Set 1 of 1'), findsOneWidget);
    },
  );

  testWidgets(
    'Skip to set-up ends the rest before a new exercise and the set-up follows',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 90,
        setupSeconds: 45,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', restSeconds: null);
          await builder.addStandalone('Bench Press');
          return null;
        },
      );
      await _tapDone(tester);
      expect(find.byType(RestView), findsWidgets);
      expect(
        find.text('Next up · 0:45 to set up after this rest').first,
        findsOneWidget,
      );
      // The rest asks RIR; the set-up after it does not.
      expect(find.byType(RirRow), findsWidgets);
      await tester.tap(find.text('Skip to set-up').first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(RestView), findsNothing);
      expect(find.byType(SetUpView), findsWidgets);
      expect(find.text('0:45').first, findsOneWidget);
      expect(find.byType(RirRow), findsNothing);
      await tester.tap(find.text("I'm ready").first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Bench Press'), findsOneWidget);
    },
  );

  testWidgets('set-up time 0 turns Set up off', (tester) async {
    await _pumpActiveSession(
      tester,
      restSeconds: 30,
      setupSeconds: 0,
      configure: (builder) async {
        await builder.addStandalone('Back Squat', restSeconds: 0);
        await builder.addStandalone('Bench Press', restSeconds: null);
        await builder.addStandalone('Deadlift');
        return null;
      },
    );
    // No rest: Lift follows Lift.
    await _tapDone(tester);
    expect(find.byType(SetUpView), findsNothing);
    expect(find.text('Bench Press'), findsOneWidget);
    await _pastDoneGuard(tester);
    // A rest: no set-up hint, and Lift after it.
    await _tapDone(tester);
    expect(find.byType(RestView), findsWidgets);
    expect(find.text('Skip to set-up'), findsNothing);
    expect(find.text('Next up').first, findsOneWidget);
    await _waitSeconds(tester, 30);
    expect(find.byType(RestView), findsNothing);
    expect(find.byType(SetUpView), findsNothing);
    expect(find.text('Deadlift'), findsOneWidget);
  });

  testWidgets('the same exercise twice in a row skips Set up', (tester) async {
    await _pumpActiveSession(
      tester,
      restSeconds: 30,
      configure: (builder) async {
        final heavy = await builder.addStandalone(
          'Back Squat',
          restSeconds: null,
        );
        await builder.addStandalone(
          'Back Squat',
          reuseExerciseId: heavy.exercise.id,
          restSeconds: 0,
        );
        await builder.addStandalone(
          'Back Squat',
          sets: 2,
          reuseExerciseId: heavy.exercise.id,
        );
        return null;
      },
    );
    // With a rest: no hint, and Lift after it.
    await _tapDone(tester);
    expect(find.byType(RestView), findsWidgets);
    expect(find.text('Skip to set-up'), findsNothing);
    await _waitSeconds(tester, 30);
    expect(find.byType(SetUpView), findsNothing);
    expect(find.byType(LiftView), findsOneWidget);
    // Without a rest: Lift follows Lift.
    await _tapDone(tester);
    expect(find.byType(SetUpView), findsNothing);
    expect(find.text('Set 1 of 2'), findsOneWidget);
  });

  testWidgets(
    "a circuit station change sets up for the circuit's rest between exercises, with no rest",
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addCircuit(
            'Finisher',
            ['Push-Ups', 'Goblet Squat'],
            rounds: 2,
            repRangeMin: 10,
            repRangeMax: 14,
            restBetweenExercisesSeconds: 20,
            restBetweenRoundsSeconds: 30,
          );
          return null;
        },
      );
      await _tapDone(tester);
      expect(find.byType(RestView), findsNothing);
      expect(find.byType(CountdownOverlay), findsNothing);
      expect(find.byType(SetUpView), findsWidgets);
      expect(find.text('Goblet Squat').first, findsOneWidget);
      expect(find.text('Round 1 of 2 · 10–14 reps').first, findsOneWidget);
      expect(find.text('Load for round 1').first, findsOneWidget);
      expect(find.text('0:20').first, findsOneWidget);
      expect(find.byType(RirRow), findsWidgets);
      await _pastDoneGuard(tester);
      await tester.tap(find.text("I'm ready").first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SetUpView), findsNothing);
      expect(find.byType(CountdownOverlay), findsNothing);
      expect(find.text('Goblet Squat').first, findsOneWidget);

      // A round change rests and does not set up.
      await _tapDone(tester);
      expect(find.byType(RestView), findsWidgets);
      expect(find.text('Skip to set-up'), findsNothing);
      await _waitSeconds(tester, 30);
      expect(find.byType(SetUpView), findsNothing);
      expect(find.text('Round 2 of 2'), findsOneWidget);
    },
  );

  testWidgets('a set-up saved with time left resumes into the set-up', (
    tester,
  ) async {
    await _pumpActiveSession(
      tester,
      configure: (builder) async {
        final squat = await builder.addStandalone('Back Squat');
        final bench = await builder.addStandalone('Bench Press');
        await builder.db.exerciseNotesDao.addNote(bench.exercise.id, 'Pin 4');
        return _SavedProgress(
          wodId: builder.wodId,
          itemIdx: 1,
          setIdx: 0,
          circuitExIdx: 0,
          sets: {
            '${squat.exercise.id}': [_setJson(weight: 100, reps: 5)],
            '${bench.exercise.id}': [_setJson(weight: 70, reps: 8)],
          },
          items: [_standaloneItemJson(squat), _standaloneItemJson(bench)],
          stage: 'setUp',
          stageEndsAtMs: DateTime.now()
              .add(const Duration(seconds: 40))
              .millisecondsSinceEpoch,
        );
      },
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SetUpView), findsWidgets);
    expect(_flood(tester), FloodColors.setUp);
    expect(find.text('Bench Press').first, findsOneWidget);
    expect(find.text('70 kg × 8').first, findsOneWidget);
    expect(find.text('Pin 4').first, findsOneWidget);
    // Nothing was logged in this run, so no RIR row.
    expect(find.byType(RirRow), findsNothing);
    await _waitSeconds(tester, 41);
    expect(find.byType(SetUpView), findsNothing);
    expect(find.text('Set 1 of 1'), findsOneWidget);
  });

  testWidgets(
    'a rest resumed before a new exercise still leads into its set-up',
    (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 90,
        setupSeconds: 30,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat');
          final bench = await builder.addStandalone('Bench Press');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 1,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              '${squat.exercise.id}': [_setJson(weight: 100, reps: 5)],
              '${bench.exercise.id}': [_setJson(weight: 70, reps: 8)],
            },
            items: [_standaloneItemJson(squat), _standaloneItemJson(bench)],
            stage: 'rest',
            stageEndsAtMs: DateTime.now()
                .add(const Duration(seconds: 20))
                .millisecondsSinceEpoch,
          );
        },
      );
      expect(find.byType(RestView), findsWidgets);
      expect(find.text('Skip to set-up').first, findsOneWidget);
      await _waitSeconds(tester, 20);
      expect(find.byType(RestView), findsNothing);
      expect(find.byType(SetUpView), findsWidgets);
      expect(find.text('0:30').first, findsOneWidget);
      // The set-up runs on to Lift (and its go sound plays out).
      await _waitSeconds(tester, 31);
      expect(find.byType(SetUpView), findsNothing);
      expect(find.text('Bench Press'), findsOneWidget);
    },
  );

  // ── Finish (through the temporary Finish action until S11) ─────────────────

  testWidgets(
    'standalone workout with all sets logged finishes without incomplete warning',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          return _SavedProgress.completeStandalone(
            wodId: builder.wodId,
            exerciseIds: [squat.exercise.id],
            loggedSetsByExercise: {
              squat.exercise.id: [
                _setJson(weight: 100, reps: 5),
                _setJson(weight: 102.5, reps: 5),
              ],
            },
            currentSetIdx: 2,
          );
        },
      );

      await _openReview(tester);

      expect(find.text('Review & finish'), findsOneWidget);
      expect(find.text('1 of 1 exercises done'), findsOneWidget);
      expect(_statValue(tester, 'Completed / resolved'), '1');
      expect(_statValue(tester, 'Sets logged'), '2');
      expect(find.text('Finish with unfinished work?'), findsNothing);

      await _tapReviewFinish(tester);
      await tester.pump();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'a failed save keeps the workout and its saved progress',
    (tester) async {
      // Regression (#38): progress was cleared before the DB writes, which
      // were not atomic, so a failure mid-save lost the workout.
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          return _SavedProgress.completeStandalone(
            wodId: builder.wodId,
            exerciseIds: [squat.exercise.id],
            loggedSetsByExercise: {
              squat.exercise.id: [
                _setJson(weight: 100, reps: 5),
                _setJson(weight: 102.5, reps: 5),
              ],
            },
            currentSetIdx: 2,
          );
        },
      );
      await harness.db.customStatement(
        "CREATE TRIGGER fail_set_insert BEFORE INSERT ON workout_sets "
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );

      await _openReview(tester);
      await _tapReviewFinish(tester);

      expect(await _sessionCount(harness.db), 0);
      expect(await _setCount(harness.db), 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('workout_progress_${100}'), isTrue);
      expect(find.textContaining("Couldn't save the workout"), findsOneWidget);

      // Once the cause is gone, finishing again saves everything.
      await harness.db.customStatement('DROP TRIGGER fail_set_insert');
      await _openReview(tester);
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
      expect(await _setCount(harness.db), 2);
      expect(prefs.containsKey('workout_progress_${100}'), isFalse);
    },
  );

  testWidgets(
    'RIR picked before an app kill survives resume and is saved',
    (tester) async {
      // Regression (#39): saved progress kept weight/reps/duration only, so
      // resuming dropped the RIR of sets already done.
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          return _SavedProgress.completeStandalone(
            wodId: builder.wodId,
            exerciseIds: [squat.exercise.id],
            loggedSetsByExercise: {
              squat.exercise.id: [
                _setJson(weight: 100, reps: 5, rir: 2),
                _setJson(weight: 102.5, reps: 5, rir: 0),
              ],
            },
            currentSetIdx: 2,
          );
        },
      );

      await _openReview(tester);
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);

      final rows = await harness.db
          .customSelect(
            'SELECT set_number, rir, rpe FROM workout_sets ORDER BY set_number',
          )
          .get();
      expect(
        rows.map((r) => (r.read<double?>('rir'), r.read<double?>('rpe'))),
        [(2.0, 8.0), (0.0, 10.0)],
      );
    },
  );

  testWidgets(
    'the same exercise twice in one workout keeps separate sets',
    (tester) async {
      // Regression (#41): set data was keyed by exercise id, so two slots
      // of the same exercise shared one list and saved it twice.
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final heavy = await builder.addStandalone('Back Squat', sets: 2);
          final backOff = await builder.addStandalone(
            'Back Squat',
            sets: 2,
            reuseExerciseId: heavy.exercise.id,
          );
          final heavySlot = heavy.templateExercise.id;
          final backOffSlot = backOff.templateExercise.id;
          return _SavedProgress(
            wodId: builder.wodId,
            version: 2,
            itemIdx: 1,
            setIdx: 2,
            circuitExIdx: 0,
            sets: {
              '$heavySlot': [
                _setJson(weight: 140, reps: 3),
                _setJson(weight: 140, reps: 3),
              ],
              '$backOffSlot': [
                _setJson(weight: 100, reps: 8),
                _setJson(weight: 100, reps: 7),
              ],
            },
            items: [
              for (final e in [heavy, backOff])
                {
                  ..._standaloneItemJson(e),
                  'slots': [
                    {'t': e.templateExercise.id, 'e': e.exercise.id},
                  ],
                },
            ],
          );
        },
      );

      await _openReview(tester);
      expect(_statValue(tester, 'Sets logged'), '4');
      await _tapReviewFinish(tester);
      await _finishOverlay(tester);

      final rows = await harness.db
          .customSelect(
            'SELECT weight_kg, reps FROM workout_sets ORDER BY id',
          )
          .get();
      expect(
        rows.map((r) => (r.read<double>('weight_kg'), r.read<int>('reps'))),
        [(140.0, 3), (140.0, 3), (100.0, 8), (100.0, 7)],
      );
    },
  );

  testWidgets(
    'Finish does nothing while the resume prompt is up',
    (tester) async {
      // Regression (#24): the header's Finish stayed active behind the
      // resume / restart / discard prompt.
      final harness = await _pumpActiveSession(
        tester,
        autoResume: false,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          return _SavedProgress.completeStandalone(
            wodId: builder.wodId,
            exerciseIds: [squat.exercise.id],
            loggedSetsByExercise: {
              squat.exercise.id: [
                _setJson(weight: 100, reps: 5),
                _setJson(weight: 102.5, reps: 5),
              ],
            },
            currentSetIdx: 2,
          );
        },
      );

      expect(find.byType(ResumePromptOverlay), findsOneWidget);
      final finish = find.widgetWithText(TextAction, 'Finish');
      expect(tester.widget<TextAction>(finish).onPressed, isNull);
      await tester.tap(finish, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Review & finish'), findsNothing);
      expect(await _sessionCount(harness.db), 0);
    },
  );

  testWidgets(
    'circuit final round registers complete before finish warning decision',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit(
            'Conditioning Circuit',
            ['Burpee', 'Kettlebell Swing'],
            rounds: 2,
            repRangeMin: 0,
            repRangeMax: 0,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 1,
            circuitExIdx: 1,
            sets: {
              for (final entry in circuit.exercises)
                '${entry.exercise.id}': [_setJson(), _setJson()],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );

      await _tapDone(tester);
      await tester.pumpAndSettle();
      expect(find.text('All sets logged'), findsOneWidget);

      await _openReview(tester);

      expect(find.text('2 of 2 exercises done'), findsOneWidget);
      expect(_statValue(tester, 'Completed / resolved'), '2');

      await _tapReviewFinish(tester);
      await tester.pump();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'mixed logged skipped and untouched sets only treats untouched planned sets as unfinished',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final press = await builder.addStandalone('Overhead Press', sets: 3);
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 1,
            circuitExIdx: 0,
            sets: {
              '${press.exercise.id}': [
                _setJson(weight: 45, reps: 8),
                _setJson(),
                _setJson(),
              ],
            },
            items: [
              _standaloneItemJson(press, skippedSets: [2]),
            ],
          );
        },
      );

      await _openReview(tester);

      expect(find.text('0 of 1 exercises done'), findsOneWidget);
      expect(_statValue(tester, 'Sets logged'), '1');
      expect(find.text('Unfinished · 1'), findsOneWidget);
      expect(find.text('• Overhead Press'), findsOneWidget);

      await _tapReviewFinish(tester);
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 0 of 1 exercises'), findsOneWidget);
      expect(find.text('• Overhead Press'), findsOneWidget);
    },
  );

  testWidgets(
    'fully skipped exercises and sets are resolved and finish without warning',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final accessory = await builder.addStandalone('Cable Fly', sets: 2);
          final curls = await builder.addStandalone('Hammer Curl', sets: 2);
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 1,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              '${accessory.exercise.id}': [_setJson(), _setJson()],
              '${curls.exercise.id}': [_setJson(), _setJson()],
            },
            items: [
              _standaloneItemJson(accessory, skipped: true),
              _standaloneItemJson(curls, skippedSets: [0, 1]),
            ],
          );
        },
      );

      await _openReview(tester);

      expect(find.text('2 of 2 exercises done'), findsOneWidget);
      expect(_statValue(tester, 'Skipped'), '1');
      expect(find.text('Unfinished · 1'), findsNothing);

      await _tapReviewFinish(tester);
      await tester.pump();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'incomplete warning names unfinished exercises and keep going versus finish anyway work',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final bench = await builder.addStandalone('Bench Press');
          final row = await builder.addStandalone('Barbell Row');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 1,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              '${bench.exercise.id}': [_setJson(weight: 80, reps: 6)],
              '${row.exercise.id}': [_setJson()],
            },
            items: [_standaloneItemJson(bench), _standaloneItemJson(row)],
          );
        },
      );

      await _openReview(tester);
      expect(await _sessionCount(harness.db), 0);

      await _tapReviewFinish(tester);
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 1 of 2 exercises'), findsOneWidget);
      expect(find.text('• Barbell Row'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Keep going'));
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      expect(find.text('Barbell Row'), findsOneWidget);
      expect(await _sessionCount(harness.db), 0);

      await _openReview(tester);
      await _tapReviewFinish(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Finish anyway'));
      await tester.pump();

      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'opening review does not complete and rapid final finish still creates one session',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final deadlift = await builder.addStandalone('Deadlift');
          return _SavedProgress.completeStandalone(
            wodId: builder.wodId,
            exerciseIds: [deadlift.exercise.id],
            loggedSetsByExercise: {
              deadlift.exercise.id: [_setJson(weight: 140, reps: 3)],
            },
            currentSetIdx: 1,
          );
        },
      );

      await _openReview(tester);
      expect(find.text('Review & finish'), findsOneWidget);
      expect(await _sessionCount(harness.db), 0);

      final finishButton = find.widgetWithText(FilledButton, 'Finish');
      await tester.tap(finishButton);
      await tester.tap(finishButton, warnIfMissed: false);
      await tester.pump();

      await _finishOverlay(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'duplicate unfinished exercise names retain count and visible entries',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final first = await builder.addStandalone('Single Arm Row');
          final second = await builder.addStandalone('Single Arm Row');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              '${first.exercise.id}': [_setJson()],
              '${second.exercise.id}': [_setJson()],
            },
            items: [_standaloneItemJson(first), _standaloneItemJson(second)],
          );
        },
      );

      await _openReview(tester);

      expect(find.text('0 of 2 exercises done'), findsOneWidget);
      expect(find.text('Unfinished · 2'), findsOneWidget);
      expect(find.text('• Single Arm Row'), findsNWidgets(2));

      await _tapReviewFinish(tester);
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 0 of 2 exercises'), findsOneWidget);
      expect(find.text('• Single Arm Row'), findsNWidgets(2));
    },
  );

}

Future<_Harness> _pumpActiveSession(
  WidgetTester tester, {
  required Future<_SavedProgress?> Function(_WorkoutBuilder builder) configure,
  bool autoResume = true,
  int restSeconds = 0,
  int setupSeconds = 60,
  Size size = const Size(1200, 1600),
}) async {
  await tester.binding.setSurfaceSize(size);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final builder = _WorkoutBuilder(
    db,
    restSeconds: restSeconds,
    setupSeconds: setupSeconds,
  );
  await builder.seedBaseWorkout();
  final savedProgress = await configure(builder);
  SharedPreferences.setMockInitialValues({
    if (savedProgress != null)
      'workout_progress_${builder.wodId}': jsonEncode(savedProgress.toJson()),
  });
  final wakeLock = FakeScreenWakeLock();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        screenWakeLockProvider.overrideWithValue(wakeLock),
      ],
      child: MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: ActiveSessionScreen(
          result: builder.result(),
          autoResume: autoResume,
        ),
      ),
    ),
  );
  // Wait for the load (history, PRs, saved progress) without settling: a
  // resumed rest animates its level.
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  await tester.pump();

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
    await tester.binding.setSurfaceSize(null);
  });

  return _Harness(db, wakeLock);
}

/// Taps the Lift view's Done. Pumps only a little: a rest's level is
/// animating afterwards, so nothing here waits for it to settle.
Future<void> _tapDone(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Waits out the screen's guard against a double tap on Done (400 ms), for
/// a second deliberate tap soon after the first.
Future<void> _pastDoneGuard(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 200));

/// Picks [label] on the RIR row. Under a flood the row exists twice (one
/// copy per ink); both call the same callback.
Future<void> _pickRir(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(of: find.byType(RirRow), matching: find.text(label))
        .first,
    warnIfMissed: false,
  );
  await tester.pump();
}

double? _rirSelected(WidgetTester tester) =>
    tester.widget<RirRow>(find.byType(RirRow).first).value;

Future<void> _waitSeconds(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

FloodColors? _flood(WidgetTester tester) =>
    tester.widget<StateFlood>(find.byType(StateFlood)).flood;

double _level(WidgetTester tester) =>
    tester.widget<StateFlood>(find.byType(StateFlood)).level.value;

Future<void> _openReview(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(TextAction, 'Finish'));
  await tester.pumpAndSettle();
}

Future<void> _tapReviewFinish(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
  await tester.pumpAndSettle();
}

Future<void> _finishOverlay(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 2500));
  await tester.pumpAndSettle();
}

String _statValue(WidgetTester tester, String label) {
  final text = find.descendant(
    of: find.byType(AppSheet),
    matching: find.text(label),
  );
  final row = tester.widget<Row>(
    find.ancestor(of: text, matching: find.byType(Row)).first,
  );
  final value = row.children.whereType<Text>().last.data;
  expect(value, isNotNull);
  return value!;
}

Future<int> _sessionCount(AppDatabase db) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS count FROM workout_sessions')
      .getSingle();
  return row.read<int>('count');
}

Future<int> _setCount(AppDatabase db) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS count FROM workout_sets')
      .getSingle();
  return row.read<int>('count');
}

/// The rows of the newest stored session, in insert order:
/// "exerciseId set weight reps seconds rir rpe".
Future<List<String>> _storedRows(AppDatabase db) async {
  final rows = await db.customSelect('''
    SELECT exercise_id, set_number, weight_kg, reps, duration_seconds, rir, rpe
    FROM workout_sets
    WHERE session_id = (SELECT MAX(id) FROM workout_sessions)
    ORDER BY id
  ''').get();
  return [
    for (final r in rows)
      [
        r.read<int>('exercise_id'),
        r.read<int>('set_number'),
        r.read<double>('weight_kg'),
        r.read<int>('reps'),
        r.readNullable<int>('duration_seconds'),
        r.readNullable<double>('rir'),
        r.readNullable<double>('rpe'),
      ].join(' '),
  ];
}

/// The newest stored session: "name wodTemplateId week".
Future<String> _storedSession(AppDatabase db) async {
  final r = await db.customSelect('''
    SELECT workout_name, wod_template_id, week_number FROM workout_sessions
    WHERE id = (SELECT MAX(id) FROM workout_sessions)
  ''').getSingle();
  return [
    r.read<String>('workout_name'),
    r.readNullable<int>('wod_template_id'),
    r.readNullable<int>('week_number'),
  ].join(' ');
}

Map<String, Object> _setJson({
  double weight = 0,
  int reps = 0,
  int duration = 0,
  double? rir,
}) => {'w': weight, 'r': reps, 'd': duration, 'i': ?rir};

Map<String, Object?> _standaloneItemJson(
  WodExerciseEntry entry, {
  bool skipped = false,
  List<int> skippedSets = const [],
}) => {
  'type': 'standalone',
  'exerciseId': entry.templateExercise.exerciseId,
  'isAdHoc': false,
  'skipped': skipped,
  'skippedSets': skippedSets,
};

class _Harness {
  final AppDatabase db;
  final FakeScreenWakeLock wakeLock;

  _Harness(this.db, this.wakeLock);
}

class _SavedProgress {
  final int wodId;
  final int itemIdx;
  final int setIdx;
  final int circuitExIdx;
  final Map<String, List<Map<String, Object>>> sets;
  final List<Map<String, Object?>> items;
  final int? version;
  final String? stage;
  final int? stageEndsAtMs;

  _SavedProgress({
    required this.wodId,
    required this.itemIdx,
    required this.setIdx,
    required this.circuitExIdx,
    required this.sets,
    required this.items,
    this.version,
    this.stage,
    this.stageEndsAtMs,
  });

  factory _SavedProgress.completeStandalone({
    required int wodId,
    required List<int> exerciseIds,
    required Map<int, List<Map<String, Object>>> loggedSetsByExercise,
    required int currentSetIdx,
  }) {
    return _SavedProgress(
      wodId: wodId,
      itemIdx: 0,
      setIdx: currentSetIdx,
      circuitExIdx: 0,
      sets: {for (final id in exerciseIds) '$id': loggedSetsByExercise[id]!},
      items: [
        for (final id in exerciseIds)
          {
            'type': 'standalone',
            'exerciseId': id,
            'isAdHoc': false,
            'skipped': false,
            'skippedSets': <int>[],
          },
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'v': ?version,
    'itemIdx': itemIdx,
    'setIdx': setIdx,
    'circuitExIdx': circuitExIdx,
    'sets': sets,
    'items': items,
    'savedAt': DateTime(2026, 9, 4, 12).millisecondsSinceEpoch,
    'stage': ?stage,
    'stageEndsAt': ?stageEndsAtMs,
  };
}

class _WorkoutBuilder {
  final AppDatabase db;
  final int programId = 1;
  final int phaseId = 10;
  final int wodId = 100;

  int _nextExerciseId = 1;
  int _nextTemplateExerciseId = 1000;
  int _nextGroupId = 2000;
  final List<WodItem> _items = [];

  /// The workout's rest between sets.
  final int restSeconds;

  /// The workout's set-up time between exercises.
  final int setupSeconds;

  _WorkoutBuilder(this.db, {this.restSeconds = 0, this.setupSeconds = 60});

  Future<void> seedBaseWorkout() async {
    await db.customSelect('SELECT 1').get();
    await db
        .into(db.programs)
        .insert(
          ProgramsCompanion.insert(
            id: Value(programId),
            name: 'QA Program',
            status: const Value(0),
          ),
        );
    await db
        .into(db.programPhases)
        .insert(
          ProgramPhasesCompanion.insert(
            id: Value(phaseId),
            programId: programId,
            phaseNumber: 1,
            name: 'Base',
            durationWeeks: 4,
          ),
        );
    await db
        .into(db.wodTemplates)
        .insert(
          WodTemplatesCompanion.insert(
            id: Value(wodId),
            phaseId: Value(phaseId),
            wodNumber: 1,
            name: 'QA Workout',
            restSeconds: Value(restSeconds),
            setupSeconds: Value(setupSeconds),
          ),
        );
  }

  Future<WodExerciseEntry> addStandalone(
    String name, {
    int sets = 1,
    int repRangeMin = 6,
    int repRangeMax = 10,
    double? targetRir,
    bool isTimed = false,
    String? mode,
    int? reuseExerciseId,
    int? restSeconds = 0,
  }) async {
    final entry = await _addExercise(
      name,
      sortOrder: _items.length,
      sets: sets,
      repRangeMin: repRangeMin,
      repRangeMax: repRangeMax,
      targetRir: targetRir,
      mode: mode ?? (isTimed ? 'timed' : 'weighted_reps'),
      reuseExerciseId: reuseExerciseId,
    );
    // A null rest uses the workout's.
    _items.add(StandaloneWodExercise(entry: entry, restSeconds: restSeconds));
    return entry;
  }

  Future<WodCircuit> addCircuit(
    String name,
    List<String> exerciseNames, {
    required int rounds,
    int repRangeMin = 6,
    int repRangeMax = 10,
    Set<String> timedExerciseNames = const {},
    Map<String, int> repRangeMinByName = const {},
    int restBetweenExercisesSeconds = 0,
    int restBetweenRoundsSeconds = 0,
  }) async {
    final groupId = _nextGroupId++;
    await db
        .into(db.wodExerciseGroups)
        .insert(
          WodExerciseGroupsCompanion.insert(
            id: Value(groupId),
            wodTemplateId: wodId,
            sortOrder: _items.length,
            name: Value(name),
            rounds: Value(rounds),
            restBetweenExercisesSeconds: Value(restBetweenExercisesSeconds),
            restBetweenRoundsSeconds: Value(restBetweenRoundsSeconds),
          ),
        );
    final entries = <WodExerciseEntry>[];
    for (int i = 0; i < exerciseNames.length; i++) {
      entries.add(
        await _addExercise(
          exerciseNames[i],
          sortOrder: i,
          sets: 1,
          repRangeMin: repRangeMinByName[exerciseNames[i]] ?? repRangeMin,
          repRangeMax: repRangeMax,
          groupId: groupId,
          mode: timedExerciseNames.contains(exerciseNames[i])
              ? 'timed'
              : 'weighted_reps',
        ),
      );
    }
    final circuit = WodCircuit(
      groupId: groupId,
      name: name,
      rounds: rounds,
      restBetweenExercisesSeconds: restBetweenExercisesSeconds,
      restBetweenRoundsSeconds: restBetweenRoundsSeconds,
      exercises: entries,
    );
    _items.add(circuit);
    return circuit;
  }

  Future<WodExerciseEntry> _addExercise(
    String name, {
    required int sortOrder,
    required int sets,
    required int repRangeMin,
    required int repRangeMax,
    double? targetRir,
    int? groupId,
    String mode = 'weighted_reps',
    int? reuseExerciseId,
  }) async {
    final isTimed = mode == 'timed';
    final exerciseId = reuseExerciseId ?? _nextExerciseId++;
    if (reuseExerciseId == null) {
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: Value(exerciseId),
              name: name,
              category: const Value('Strength'),
              isTimed: Value(isTimed),
              trackingMode: Value(mode),
            ),
          );
    }
    final templateExerciseId = _nextTemplateExerciseId++;
    await db
        .into(db.wodTemplateExercises)
        .insert(
          WodTemplateExercisesCompanion.insert(
            id: Value(templateExerciseId),
            wodTemplateId: wodId,
            exerciseId: exerciseId,
            sortOrder: sortOrder,
            groupId: Value(groupId),
            targetSets: Value(sets),
            repRangeMin: Value(repRangeMin),
            repRangeMax: Value(repRangeMax),
            targetRir: Value(targetRir),
            restSeconds: const Value(0),
            restBetweenSetsSeconds: const Value(0),
          ),
        );
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return WodExerciseEntry(
      templateExercise: WodTemplateExercise(
        id: templateExerciseId,
        wodTemplateId: wodId,
        exerciseId: exerciseId,
        sortOrder: sortOrder,
        groupId: groupId,
        targetSets: sets,
        repRangeMin: repRangeMin,
        repRangeMax: repRangeMax,
        targetRir: targetRir,
        restSeconds: 0,
        restBetweenSetsSeconds: 0,
        syncId: 'te-$templateExerciseId',
        updatedAt: epoch,
      ),
      exercise: Exercise(
        id: exerciseId,
        name: name,
        category: 'Strength',
        isTimed: isTimed,
        trackingMode: mode,
        muscleNeedsReview: false,
        muscleReviewNote: null,
        archived: false,
        deprecated: false,
        syncId: 'ex-$exerciseId',
        updatedAt: epoch,
      ),
      suggestion: WeightSuggestion.noHistory,
    );
  }

  Future<Exercise> addLibraryExercise(
    String name, {
    bool isTimed = false,
    String category = 'Strength',
  }) async {
    final exerciseId = _nextExerciseId++;
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: Value(exerciseId),
            name: name,
            category: Value(category),
            isTimed: Value(isTimed),
            trackingMode: Value(isTimed ? 'timed' : 'weighted_reps'),
          ),
        );
    return (await db.exercisesDao.getAllExercises())
        .firstWhere((e) => e.id == exerciseId);
  }

  Future<void> addVariation(int exerciseId, int variationExerciseId) =>
      db.exerciseVariationsDao.addVariation(exerciseId, variationExerciseId);

  /// A finished session of this workout on 20 Nov 2026: each exercise's
  /// sets as (weight, reps, seconds).
  Future<void> addHistory(Map<int, List<(double, int, int)>> sets) async {
    await db.sessionsDao.saveCompletedSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 11, 20),
        workoutName: 'QA Workout',
        wodTemplateId: Value(wodId),
      ),
      (sessionId) => [
        for (final e in sets.entries)
          for (var i = 0; i < e.value.length; i++)
            WorkoutSetsCompanion.insert(
              sessionId: sessionId,
              exerciseId: e.key,
              setNumber: i + 1,
              weightKg: e.value[i].$1,
              reps: e.value[i].$2,
              durationSeconds: Value(e.value[i].$3),
            ),
      ],
    );
  }

  NextWodResult result() {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return NextWodResult(
      program: Program(
        id: 1,
        name: 'QA Program',
        status: 0,
        isPublic: false,
        syncId: 'prog-1',
        updatedAt: epoch,
      ),
      phase: ProgramPhase(
        id: 10,
        programId: 1,
        phaseNumber: 1,
        name: 'Base',
        durationWeeks: 4,
        syncId: 'phase-10',
        updatedAt: epoch,
      ),
      phaseIndex: 1,
      totalPhases: 1,
      wodTemplate: WodTemplate(
        id: 100,
        phaseId: 10,
        wodNumber: 1,
        name: 'QA Workout',
        restSeconds: restSeconds,
        setupSeconds: setupSeconds,
        isArchived: false,
        sortOrder: 0,
        syncId: 'wod-100',
        updatedAt: epoch,
      ),
      weekNumberInProgram: 1,
      totalProgramWeeks: 4,
      items: List.unmodifiable(_items),
    );
  }
}

class _FakeFlutterLocalNotificationsPlatform
    extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> cancel(int id) async {}
}
