import 'dart:convert';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart'
    show FlutterLocalNotificationsPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/next_wod_result.dart';
import 'package:workout_tracker/models/weight_suggestion.dart';
import 'package:workout_tracker/models/wod_item.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/log/active_session_screen.dart';
import 'package:workout_tracker/screens/log/widgets/ready_view.dart';
import 'package:workout_tracker/screens/log/widgets/circuit_strip.dart';
import 'package:workout_tracker/screens/log/widgets/countdown_overlay.dart';
import 'package:workout_tracker/screens/log/widgets/finish_view.dart';
import 'package:workout_tracker/screens/log/widgets/hold_view.dart';
import 'package:workout_tracker/screens/log/widgets/lift_view.dart';
import 'package:workout_tracker/screens/log/widgets/plan_sheet.dart';
import 'package:workout_tracker/screens/log/widgets/rest_view.dart';
import 'package:workout_tracker/screens/log/widgets/rir_row.dart';
import 'package:workout_tracker/screens/log/widgets/session_common.dart';
import 'package:workout_tracker/screens/log/widgets/session_top_bar.dart';
import 'package:workout_tracker/screens/log/widgets/set_up_view.dart';
import 'package:workout_tracker/screens/log/widgets/stage_motion.dart';
import 'package:workout_tracker/services/notification_service.dart';
import 'package:workout_tracker/services/screen_wake_lock.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';
import 'package:workout_tracker/widgets/exercise_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterLocalNotificationsPlatform.instance = _notifications;
    await NotificationService.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _notifications.reset();
  });

  // ── The workout-status notification (session spec §4) ─────────────────────

  group('workout-status notification', () {
    testWidgets('Lift shows the exercise and the set, with no timer', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2);
          return null;
        },
      );
      final status = _notifications.workoutStatus!;
      expect(status.title, 'Back Squat');
      expect(status.body, 'Set 1 of 2 · 0 kg × 8');
      expect(status.details?.usesChronometer, isFalse);
      expect(status.details?.actions, isNull);
    });

    testWidgets(
      'Rest is titled with the exercise, counts down and names the next set',
      (tester) async {
        await _pumpActiveSession(
          tester,
          restSeconds: 90,
          configure: (builder) async {
            final bench = await builder.addStandalone(
              'Bench Press',
              sets: 3,
              restSeconds: null,
            );
            await builder.addHistory({
              bench.exercise.id: [(82.5, 8, 0), (82.5, 8, 0), (82.5, 8, 0)],
            });
            return null;
          },
        );
        final before = DateTime.now().millisecondsSinceEpoch;
        await _tapDone(tester);
        expect(find.byType(RestView), findsWidgets);

        final status = _notifications.workoutStatus!;
        expect(status.title, 'Rest · Bench Press');
        expect(status.body, 'Next · set 2 of 3 · 82.5 kg × 8');
        expect(status.details?.usesChronometer, isTrue);
        expect(status.details?.chronometerCountDown, isTrue);
        expect(status.details?.when, greaterThanOrEqualTo(before + 89000));
        expect(status.details?.actions, isNull);
        // The rest alert (id 2002) is still scheduled for the rest's end.
        expect(_notifications.scheduledIds, [
          NotificationService.restAlertNotifId,
        ]);
      },
    );

    testWidgets(
      'Set up is titled with the next exercise and counts down, with no rest alert',
      (tester) async {
        await _pumpActiveSession(
          tester,
          setupSeconds: 45,
          configure: (builder) async {
            await builder.addStandalone('Back Squat');
            await builder.addStandalone('Deadlift', mode: 'bodyweight_reps');
            return null;
          },
        );
        final before = DateTime.now().millisecondsSinceEpoch;
        await _tapDone(tester);
        expect(find.byType(SetUpView), findsWidgets);

        final status = _notifications.workoutStatus!;
        expect(status.title, 'Set up · Deadlift');
        expect(status.body, 'Next · set 1 of 1 · 8 reps');
        expect(status.details?.usesChronometer, isTrue);
        expect(status.details?.chronometerCountDown, isTrue);
        expect(status.details?.when, greaterThanOrEqualTo(before + 44000));
        expect(_notifications.scheduledIds, isEmpty);

        await _pastDoneGuard(tester);
        await tester.tap(find.text("I'm ready").first, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(_notifications.workoutStatus!.title, 'Deadlift');
        expect(_notifications.workoutStatus!.details?.usesChronometer, isFalse);
      },
    );

    testWidgets('a circuit names the round', (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addCircuit('Core', ['Plank', 'Crunch'], rounds: 2);
          return null;
        },
      );
      expect(_notifications.workoutStatus!.body, 'Round 1 of 2 · 0 kg × 8');
      await _tapDone(tester);
      // No rest between stations: the 15 s station set-up.
      final status = _notifications.workoutStatus!;
      expect(status.title, 'Set up · Crunch');
      expect(status.body, 'Next · round 1 of 2 · 0 kg × 8');
    });

    testWidgets('Finish shows the workout as done', (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat');
          return null;
        },
      );
      await _tapDone(tester);
      expect(find.byType(FinishView), findsWidgets);
      final status = _notifications.workoutStatus!;
      expect(status.title, 'Finish · QA Workout');
      expect(status.body, 'All sets done');
      expect(status.details?.usesChronometer, isFalse);
    });
  });

  // ── Stage motion (spec 2026-12-05 §5) ─────────────────────────────────────

  group('stage motion', () {
    /// The chalk over Ready after Start, or null when it is gone.
    double? curtain(WidgetTester tester) {
      final f = find.byType(RevealCurtain);
      if (f.evaluate().isEmpty) return null;
      return tester.widget<RevealCurtain>(f).level.value;
    }

    /// The opacity the stage view [type] fades in with. Both flood copies
    /// must share it.
    Animation<double> viewFade(WidgetTester tester, Type type) {
      final fades = [
        for (final view in find.byType(type).evaluate())
          tester
              .widget<FadeTransition>(
                find
                    .ancestor(
                      of: find.byWidget(view.widget),
                      matching: find.byType(FadeTransition),
                    )
                    .first,
              )
              .opacity,
      ];
      expect(fades, isNotEmpty);
      for (final f in fades) {
        expect(identical(f, fades.first), isTrue);
      }
      return fades.first;
    }

    testWidgets(
      'Start: the chalk rises over Ready, Lift takes its place at full and '
      'the chalk drains away',
      (tester) async {
        await _pumpActiveSession(
          tester,
          start: false,
          configure: (builder) async {
            await builder.addStandalone('Back Squat', sets: 2);
            return null;
          },
        );
        expect(curtain(tester), isNull);
        await tester.tap(_readyPrimary('Start'));
        await tester.pump();
        // Clock, notification and save happen on the press.
        expect(_notifications.workoutStatus!.title, 'Back Squat');

        await tester.pump(AppMotion.rise ~/ 2);
        expect(find.byType(ReadyView), findsOneWidget);
        expect(curtain(tester), inExclusiveRange(0, 1));

        await _pastRise(tester);
        expect(find.byType(ReadyView), findsNothing);
        expect(find.byType(LiftView), findsWidgets);
        expect(curtain(tester), closeTo(1, 0.01));

        await tester.pump(AppMotion.settle ~/ 2);
        expect(curtain(tester), inExclusiveRange(0, 1));
        await tester.pump(AppMotion.settle);
        await tester.pump();
        expect(curtain(tester), isNull);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a double tap on Start starts once', (tester) async {
      var haptics = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _pumpActiveSession(
        tester,
        start: false,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2);
          return null;
        },
      );
      await tester.tap(_readyPrimary('Start'));
      await tester.pump();
      final once = haptics;
      expect(once, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 80));
      // Ready is still up under the rising chalk; the second tap is ignored.
      await tester.tap(_readyPrimary('Start'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(haptics, once);
      expect(find.byType(LiftView), findsWidgets);
      expect(find.text('Set 1 of 2'), findsOneWidget);
    });

    testWidgets('Resume: the chalk rises, the saved rest is there at full', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        autoResume: false,
        restSeconds: 90,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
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
                .add(const Duration(seconds: 60))
                .millisecondsSinceEpoch,
          );
        },
      );
      await tester.tap(_readyPrimary('Resume'));
      await tester.pump();
      await tester.pump(AppMotion.rise ~/ 2);
      expect(find.byType(ReadyView), findsOneWidget);
      // Ready shows no flood while it is held.
      expect(_flood(tester), isNull);
      await _pastRise(tester);
      expect(find.byType(ReadyView), findsNothing);
      expect(find.byType(RestView), findsWidgets);
      expect(_flood(tester), FloodColors.rest);
      expect(_level(tester), closeTo(1, 0.02));
    });

    for (final reduce in [false, true]) {
      final label = reduce ? 'under reduced motion' : 'with the rise';
      testWidgets('the rest ends at the same second $label', (tester) async {
        await _pumpActiveSession(
          tester,
          restSeconds: 10,
          reduceMotion: reduce,
          configure: (builder) async {
            await builder.addStandalone('Back Squat', sets: 2, restSeconds: null);
            return null;
          },
        );
        await tester.tap(find.text('Done'));
        await tester.pump();
        expect(find.byType(RestView), findsWidgets);
        if (reduce) {
          // A cut: full at once, and the view does not fade.
          expect(_level(tester), 1);
          expect(viewFade(tester, RestView).value, 1);
        } else {
          expect(_level(tester), 0);
          await tester.pump(AppMotion.rise ~/ 2);
          expect(_level(tester), inExclusiveRange(0.3, 1));
          await tester.pump(AppMotion.rise ~/ 2);
          expect(_level(tester), closeTo(1, 0.01));
        }
        // Up to 9.9 s after Done: still resting, the level nearly empty.
        final shown = reduce ? Duration.zero : AppMotion.rise;
        await tester.pump(const Duration(milliseconds: 9900) - shown);
        expect(find.byType(RestView), findsWidgets);
        expect(_level(tester), inExclusiveRange(0, 0.02));
        // At 10 s the rest ends and the level is empty.
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(find.byType(RestView), findsNothing);
        expect(find.text('Set 2 of 2'), findsOneWidget);
        expect(_level(tester), 0);
        await tester.pump(const Duration(milliseconds: 500));
      });
    }

    testWidgets('±15 during the rise moves the end; the drain picks it up', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 60,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2, restSeconds: null);
          return null;
        },
      );
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final mid = _level(tester);
      expect(mid, inExclusiveRange(0, 1));

      await tester.tap(find.text('+15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('1:15').first, findsOneWidget);
      expect(find.text('of 1:15').first, findsOneWidget);
      // Still rising from where it was, not snapped.
      expect(_level(tester), closeTo(mid, 0.05));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_level(tester), greaterThan(mid));
      await tester.pump(AppMotion.rise);
      expect(_level(tester), closeTo(1, 0.01));

      // The drain runs to the new end: 45 of 75 s left after 30 s.
      await _waitSeconds(tester, 30);
      expect(_level(tester), closeTo(45 / 75, 0.03));

      // It ends 75 s after Done.
      await _waitSeconds(tester, 44);
      expect(find.byType(RestView), findsWidgets);
      await _waitSeconds(tester, 1);
      expect(find.byType(RestView), findsNothing);
      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
    });

    testWidgets('−15 during the rise ends the rest at the new time', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 60,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2, restSeconds: null);
          return null;
        },
      );
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('−15').first, warnIfMissed: false);
      await tester.tap(find.text('−15').first, warnIfMissed: false);
      await tester.pump();
      expect(find.text('0:30').first, findsOneWidget);
      await tester.pump(AppMotion.rise);
      // The level rose to the new share: 30 of 60 s.
      expect(_level(tester), closeTo(0.5, 0.02));
      await _waitSeconds(tester, 29);
      expect(find.byType(RestView), findsWidgets);
      expect(_level(tester), lessThan(0.03));
      await _waitSeconds(tester, 1);
      await tester.pump();
      expect(find.byType(RestView), findsNothing);
      expect(find.text('Set 2 of 2'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets(
      'Hold → Rest: the flood rises from the hold, and the new best swells '
      'after the rise',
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
        await _waitSeconds(tester, 9);
        final held = _level(tester);
        expect(held, closeTo(9 / 45, 0.02));
        await tester.tapAt(tester.getCenter(find.byType(HoldView).first));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(find.byType(RestView), findsWidgets);
        expect(_flood(tester), FloodColors.best);
        expect(_level(tester), closeTo(held, 0.02));
        await tester.pump(AppMotion.rise ~/ 2);
        expect(_level(tester), inExclusiveRange(held, 1));
        await tester.pump(AppMotion.rise ~/ 2);
        expect(_level(tester), closeTo(1, 0.01));
        expect(
          tester.widget<RestView>(find.byType(RestView).first).newBestSwellDelay,
          AppMotion.rise,
        );
      },
    );

    testWidgets(
      'stage views fade in on a stage change, both copies on one clock; a '
      'set change in Lift does not fade',
      (tester) async {
        await _pumpActiveSession(
          tester,
          restSeconds: 30,
          configure: (builder) async {
            await builder.addStandalone('Back Squat', sets: 3, restSeconds: 0);
            await builder.addStandalone('Bench Press', sets: 1, restSeconds: null);
            return null;
          },
        );
        // Lift → Lift (no rest): no fade.
        await tester.tap(find.text('Done'));
        await tester.pump();
        expect(find.text('Set 2 of 3'), findsOneWidget);
        expect(viewFade(tester, LiftView).value, 1);

        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Done'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        // Set 3 logs into the Set up of Bench Press: a stage change.
        await tester.tap(find.text('Done'));
        await tester.pump();
        expect(find.byType(SetUpView), findsWidgets);
        await tester.pump(AppMotion.quick ~/ 2);
        // Two copies under the flood, one opacity.
        expect(find.byType(SetUpView), findsNWidgets(2));
        expect(viewFade(tester, SetUpView).value, inExclusiveRange(0, 1));
        await tester.pump(AppMotion.quick);
        expect(viewFade(tester, SetUpView).value, 1);
      },
    );

    testWidgets('under reduced motion Start and Resume cut', (tester) async {
      await _pumpActiveSession(
        tester,
        start: false,
        reduceMotion: true,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2);
          return null;
        },
      );
      await tester.tap(_readyPrimary('Start'));
      await tester.pump();
      expect(find.byType(ReadyView), findsNothing);
      expect(find.byType(LiftView), findsWidgets);
      expect(curtain(tester), isNull);
      expect(viewFade(tester, LiftView).value, 1);
    });

    testWidgets(
      'under reduced motion a new best does not wait for a rise to swell',
      (tester) async {
        await _pumpActiveSession(
          tester,
          restSeconds: 30,
          reduceMotion: true,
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
        await _waitSeconds(tester, 5);
        await tester.tapAt(tester.getCenter(find.byType(HoldView).first));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(_flood(tester), FloodColors.best);
        expect(_level(tester), 1);
        expect(
          tester.widget<RestView>(find.byType(RestView).first).newBestSwellDelay,
          Duration.zero,
        );
      },
    );
  });

  // ── Ready (spec 2026-12-05 §3) ────────────────────────────────────────────

  group('Ready', () {
    testWidgets(
      'a new session opens on Ready, saves and notifies nothing, and Start '
      'lands on the first Lift with the clock at 0:00',
      (tester) async {
        late int wodId;
        await _pumpActiveSession(
          tester,
          start: false,
          restSeconds: 90,
          configure: (builder) async {
            wodId = builder.wodId;
            final squat = await builder.addStandalone('Back Squat', sets: 3);
            await builder.addStandalone('Bench Press', sets: 2);
            await builder.addHistory({
              squat.exercise.id: [(100, 5, 0), (100, 5, 0), (100, 5, 0)],
            });
            return null;
          },
        );

        expect(find.byType(ReadyView), findsOneWidget);
        expect(find.byType(LiftView), findsNothing);
        expect(find.byType(SessionTopBar), findsNothing);
        final ready = tester.widget<ReadyView>(find.byType(ReadyView));
        expect(ready.context, 'Base · week 1 of 4');
        expect(ready.title, 'QA Workout');
        expect(ready.primaryLabel, 'Start');
        expect(ready.primarySubLabel, 'First: Back Squat · 100 kg × 5');
        // No focus line (removed by the owner): the row markers say it.
        expect(ready.focus, isNull);
        expect(ready.onStartOver, isNull);
        expect(ready.onDiscard, isNull);
        expect(
          [for (final s in ready.stats) s.label],
          ['Exercises', 'Sets', 'Minutes, about'],
        );
        expect([for (final s in ready.stats) s.value].take(2), ['2', '5']);
        expect(ready.items.map((i) => i.exercise!.name), [
          'Back Squat',
          'Bench Press',
        ]);
        expect(ready.items.map((i) => i.exercise!.state), [
          ReadyRowState.toDo,
          ReadyRowState.toDo,
        ]);

        // Time passes on Ready: still nothing saved, nothing notified.
        await tester.pump(const Duration(seconds: 3));
        expect(_notifications.workoutStatus, isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('workout_progress_$wodId'), isNull);

        final before = DateTime.now().millisecondsSinceEpoch;
        await _pressStart(tester);
        expect(find.byType(ReadyView), findsNothing);
        expect(find.byType(LiftView), findsWidgets);
        expect(find.text('Set 1 of 3'), findsOneWidget);
        expect(_elapsed(tester), '0:00');
        expect(_notifications.workoutStatus!.title, 'Back Squat');
        final saved =
            jsonDecode(prefs.getString('workout_progress_$wodId')!)
                as Map<String, dynamic>;
        expect(saved['startedAt'] as int, greaterThanOrEqualTo(before));
        expect(saved['stage'], 'lift');
      },
    );

    testWidgets('a second tap on Start does not log the first set', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        start: false,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2);
          return null;
        },
      );
      await tester.tap(_readyPrimary('Start'));
      await tester.pump();
      // Lift takes Ready's place when the chalk is full (motion spec §5).
      await _pastRise(tester);
      // Done sits where Start was.
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Set 1 of 2'), findsOneWidget);
    });

    testWidgets('Edit plan opens the plan from Ready without starting', (
      tester,
    ) async {
      late int wodId;
      await _pumpActiveSession(
        tester,
        start: false,
        configure: (builder) async {
          wodId = builder.wodId;
          await builder.addStandalone('Back Squat');
          await builder.addStandalone('Bench Press');
          return null;
        },
      );
      await tester.tap(find.text('Edit plan'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsOneWidget);
      await _closePlan(tester);
      expect(find.byType(ReadyView), findsOneWidget);
      expect(_notifications.workoutStatus, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('workout_progress_$wodId'), isNull);
    });

    testWidgets('close leaves Ready without saving', (tester) async {
      late int wodId;
      await _pumpActiveSession(
        tester,
        start: false,
        pushed: true,
        configure: (builder) async {
          wodId = builder.wodId;
          await builder.addStandalone('Back Squat');
          return null;
        },
      );
      expect(find.byType(ReadyView), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(ActiveSessionScreen), findsNothing);
      expect(find.text('Open session'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('workout_progress_$wodId'), isNull);
      expect(_notifications.workoutStatus, isNull);
    });

    /// Back Squat (2 sets, both logged) then Bench Press (3 sets), paused
    /// in the rest before the bench, started 10 minutes and saved 5
    /// minutes ago.
    Future<_SavedProgress> pausedInRest(
      _WorkoutBuilder builder, {
      bool withStart = true,
    }) async {
      final squat = await builder.addStandalone(
        'Back Squat',
        sets: 2,
        restSeconds: null,
      );
      final bench = await builder.addStandalone('Bench Press', sets: 3);
      final now = DateTime.now();
      return _SavedProgress(
        wodId: builder.wodId,
        itemIdx: 1,
        setIdx: 0,
        circuitExIdx: 0,
        sets: {
          '${squat.exercise.id}': [
            _setJson(weight: 100, reps: 5),
            _setJson(weight: 100, reps: 4),
          ],
          '${bench.exercise.id}': [
            _setJson(weight: 70, reps: 8),
            _setJson(weight: 70, reps: 8),
            _setJson(weight: 70, reps: 8),
          ],
        },
        items: [_standaloneItemJson(squat), _standaloneItemJson(bench)],
        stage: 'rest',
        stageEndsAtMs: now
            .add(const Duration(minutes: 2))
            .millisecondsSinceEpoch,
        savedAtMs: now
            .subtract(const Duration(minutes: 5))
            .millisecondsSinceEpoch,
        startedAtMs: withStart
            ? now.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch
            : null,
      );
    }

    testWidgets(
      'saved progress opens the resume form; Resume lands on the saved '
      'stage with the elapsed time carried over',
      (tester) async {
        await _pumpActiveSession(
          tester,
          autoResume: false,
          restSeconds: 90,
          configure: pausedInRest,
        );

        final ready = tester.widget<ReadyView>(find.byType(ReadyView));
        expect(ready.context, 'Paused 5 min ago');
        expect(ready.primaryLabel, 'Resume');
        expect(ready.primarySubLabel, 'Bench Press · set 1 of 3');
        expect(ready.focus, isNull);
        expect(ready.onEditPlan, isNull);
        expect(ready.onStartOver, isNotNull);
        expect(ready.onDiscard, isNotNull);
        expect(
          [for (final s in ready.stats) (s.label, s.value)],
          [('Sets done', '2'), ('Sets left', '3'), ('Time so far', '5:00')],
        );
        final squat = ready.items[0].exercise!;
        expect(squat.state, ReadyRowState.done);
        expect(squat.summary, '100 kg × 5, 4');
        expect(ready.items[1].exercise!.state, ReadyRowState.next);
        // Nothing runs or is notified before Resume.
        expect(find.byType(RestView), findsNothing);
        expect(_notifications.workoutStatus, isNull);

        await _pressStart(tester, label: 'Resume');
        expect(find.byType(ReadyView), findsNothing);
        expect(find.byType(RestView), findsWidgets);
        expect(_flood(tester), FloodColors.rest);
        expect(_notifications.workoutStatus!.title, 'Rest · Bench Press');
        expect(_elapsed(tester), startsWith('10:0'));
      },
    );

    testWidgets(
      'a blob without a start time leaves the time blank and counts from '
      'the resume',
      (tester) async {
        await _pumpActiveSession(
          tester,
          autoResume: false,
          configure: (b) => pausedInRest(b, withStart: false),
        );
        final ready = tester.widget<ReadyView>(find.byType(ReadyView));
        expect(ready.stats.last.value, '');
        await _pressStart(tester, label: 'Resume');
        expect(_elapsed(tester), '0:00');
      },
    );

    testWidgets('Start over confirms, forgets the progress and shows a fresh '
        'Ready', (tester) async {
      late int wodId;
      await _pumpActiveSession(
        tester,
        autoResume: false,
        configure: (builder) async {
          wodId = builder.wodId;
          return pausedInRest(builder);
        },
      );
      await tester.tap(find.text('Start over'));
      await tester.pumpAndSettle();
      expect(find.text('Start over?'), findsOneWidget);
      await tester.tap(find.text('Start over').last);
      await tester.pumpAndSettle();

      final ready = tester.widget<ReadyView>(find.byType(ReadyView));
      expect(ready.primaryLabel, 'Start');
      expect(ready.onStartOver, isNull);
      expect(ready.items.map((i) => i.exercise!.state), [
        ReadyRowState.toDo,
        ReadyRowState.toDo,
      ]);
      expect(ready.primarySubLabel, startsWith('First: Back Squat'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('workout_progress_$wodId'), isNull);
      expect(_notifications.workoutStatus, isNull);

      await _pressStart(tester);
      expect(find.text('Set 1 of 2'), findsOneWidget);
      expect(_elapsed(tester), '0:00');
    });

    testWidgets('Discard confirms, forgets the progress and leaves', (
      tester,
    ) async {
      late _Harness harness;
      late int wodId;
      harness = await _pumpActiveSession(
        tester,
        autoResume: false,
        pushed: true,
        configure: (builder) async {
          wodId = builder.wodId;
          return pausedInRest(builder);
        },
      );
      await tester.tap(find.text('Discard workout'));
      await tester.pumpAndSettle();
      expect(find.text('Discard workout?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(ActiveSessionScreen), findsNothing);
      expect(find.text('Open session'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('workout_progress_$wodId'), isNull);
      expect(await _sessionCount(harness.db), 0);
    });

    testWidgets('autoResume skips Ready and goes straight to the saved stage', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        autoResume: true,
        restSeconds: 90,
        configure: pausedInRest,
      );
      expect(find.byType(ReadyView), findsNothing);
      expect(find.byType(RestView), findsWidgets);
      expect(_elapsed(tester), startsWith('10:0'));
    });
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

      // The last set: no rest; Finish, with RIR 1 on its row.
      await _tapDone(tester);
      expect(find.byType(RestView), findsNothing);
      expect(find.byType(FinishView), findsOneWidget);
      await _pickRir(tester, '1');

      await _saveWorkout(tester);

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
      expect(find.byType(FinishView), findsOneWidget);

      await _saveWorkout(tester);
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
      expect(find.byType(FinishView), findsOneWidget);

      await _saveWorkout(tester);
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
      expect(find.byType(FinishView), findsOneWidget);

      await _saveWorkout(tester);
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

  // ── Finish (session spec §4 "Finish") ─────────────────────────────────────

  testWidgets(
    'the last set opens Finish with time, sets, volume, the change since last time and new bests',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        setupSeconds: 0,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          final bench = await builder.addStandalone('Bench Press');
          await builder.addHistory({
            squat.exercise.id: [(80, 8, 0), (80, 8, 0)],
            bench.exercise.id: [(60, 10, 0)],
          });
          return null;
        },
      );

      // 80 → 82.5 kg carries to set 2: one new best.
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pump();
      await _tapDone(tester);
      await _pastDoneGuard(tester);
      await _tapDone(tester);
      await _pastDoneGuard(tester);
      expect(find.text('Bench Press'), findsOneWidget);
      await _tapDone(tester);

      expect(find.byType(FinishView), findsOneWidget);
      expect(find.byType(SessionTopBar), findsNothing);
      expect(find.text('Workout done'), findsOneWidget);
      expect(find.text('QA Workout · week 1'), findsOneWidget);
      expect(_finishStat(tester, 'Sets'), '3');
      // 82.5 × 8 × 2 + 60 × 10 = 1920 kg against 1880 kg last time.
      expect(_finishStat(tester, 'Volume'), '1.9 t');
      expect(find.text('▲ 2.1% volume on your last QA Workout'), findsOneWidget);
      expect(find.text('1 new best · Back Squat 82.5 kg × 8'), findsOneWidget);
      expect(find.text('Top set 82.5 kg × 8'), findsOneWidget);
      expect(find.text('▲ 2.5 kg'), findsOneWidget);
      expect(find.text('Top set 60 kg × 10'), findsOneWidget);
      expect(find.text('Same as last time'), findsOneWidget);
      // The last set's RIR is asked here, and it is written to that set.
      expect(find.byType(RirRow), findsOneWidget);
      await _pickRir(tester, '3');

      await _saveWorkout(tester);
      expect(await _storedRows(harness.db), [
        '1 1 82.5 8 null null null',
        '1 2 82.5 8 null null null',
        '2 1 60.0 10 null 3.0 7.0',
      ]);
      expect(find.byType(FinishView), findsNothing);
    },
  );

  testWidgets(
    'a workout with no earlier session shows no volume change and first-time rows',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat');
          return null;
        },
      );
      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      expect(find.textContaining('volume on your last'), findsNothing);
      expect(find.text('First time'), findsOneWidget);
    },
  );

  testWidgets(
    'a complete workout finishes from the plan without the incomplete warning',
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

      await _finishFromPlan(tester);
      expect(find.text('Finish with unfinished work?'), findsNothing);
      expect(find.byType(FinishView), findsOneWidget);
      expect(_finishStat(tester, 'Sets'), '2');
      expect(_finishStat(tester, 'Volume'), '1.0 t');
      // Finish from the plan does not ask for an RIR.
      expect(find.byType(RirRow), findsNothing);
      expect(await _sessionCount(harness.db), 0);

      await _saveWorkout(tester);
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

      await _finishFromPlan(tester);
      await _saveWorkout(tester);

      expect(await _sessionCount(harness.db), 0);
      expect(await _setCount(harness.db), 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('workout_progress_${100}'), isTrue);
      expect(find.textContaining("Couldn't save the workout"), findsOneWidget);
      expect(find.byType(FinishView), findsOneWidget);

      // Once the cause is gone, saving again saves everything.
      await harness.db.customStatement('DROP TRIGGER fail_set_insert');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _saveWorkout(tester);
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

      await _finishFromPlan(tester);
      await _saveWorkout(tester);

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

      await _finishFromPlan(tester);
      expect(_finishStat(tester, 'Sets'), '4');
      await _saveWorkout(tester);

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
    'the plan cannot be opened while the resume form is up',
    (tester) async {
      // Regression (#24): the header's Finish stayed active behind the
      // resume / restart / discard prompt. Finish now lives in the plan,
      // and the resume form (Ready) has no top bar and no "Edit plan".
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

      expect(_readyPrimary('Resume'), findsOneWidget);
      expect(find.byType(SessionTopBar), findsNothing);
      expect(tester.widget<ReadyView>(find.byType(ReadyView)).onEditPlan, isNull);
      expect(find.byType(PlanSheet), findsNothing);
      expect(await _sessionCount(harness.db), 0);
    },
  );

  testWidgets(
    'circuit final round registers complete and opens Finish',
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
      expect(find.byType(FinishView), findsOneWidget);

      await _saveWorkout(tester);
      expect(find.text('Finish with unfinished work?'), findsNothing);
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

      await _finishFromPlan(tester);

      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 0 of 1 exercises'), findsOneWidget);
      expect(find.text('• Overhead Press'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Finish anyway'));
      await tester.pumpAndSettle();
      expect(_finishStat(tester, 'Sets'), '1');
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

      await _openPlan(tester);
      expect(_inPlan(find.text('Skipped')), findsOneWidget);
      expect(find.text('0 of 0 sets · 1 exercise to go'), findsOneWidget);
      await tester.tap(find.text('Finish workout'));
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      expect(find.byType(FinishView), findsOneWidget);
      await _saveWorkout(tester);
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

      await _finishFromPlan(tester);
      expect(await _sessionCount(harness.db), 0);
      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 1 of 2 exercises'), findsOneWidget);
      expect(find.text('• Barbell Row'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Keep going'));
      await tester.pumpAndSettle();

      expect(find.text('Finish with unfinished work?'), findsNothing);
      expect(find.byType(FinishView), findsNothing);
      expect(find.byType(LiftView), findsOneWidget);
      expect(find.text('Barbell Row'), findsOneWidget);
      expect(await _sessionCount(harness.db), 0);

      await _finishFromPlan(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Finish anyway'));
      await tester.pumpAndSettle();
      expect(find.byType(FinishView), findsOneWidget);
      expect(_finishStat(tester, 'Sets'), '1');

      await _saveWorkout(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'Back to the workout returns to Lift, or to the plan when every set is logged',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat', sets: 2);
          return null;
        },
      );

      // Early: Finish anyway, then back to the set at the cursor.
      await _finishFromPlan(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Finish anyway'));
      await tester.pumpAndSettle();
      expect(find.byType(FinishView), findsOneWidget);
      await tester.tap(find.text('Back to the workout'));
      await tester.pumpAndSettle();
      expect(find.byType(FinishView), findsNothing);
      expect(find.text('Set 1 of 2'), findsOneWidget);

      // Complete: nothing is left to lift, so back opens the plan.
      await _tapDone(tester);
      await _pastDoneGuard(tester);
      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      await tester.tap(find.text('Back to the workout'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsOneWidget);
      // Set 2 had no value to log (no history to prefill it).
      expect(_inPlan(find.text('Done · 0 kg × 8')), findsOneWidget);
      await _closePlan(tester);
      expect(find.byType(FinishView), findsOneWidget);
    },
  );

  testWidgets(
    'a rapid double tap on Save workout still creates one session',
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

      await _finishFromPlan(tester);
      expect(await _sessionCount(harness.db), 0);

      final save = find.text('Save workout');
      await tester.tap(save);
      await tester.tap(save, warnIfMissed: false);
      await tester.pump();
      await tester.pumpAndSettle();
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

      await _finishFromPlan(tester);

      expect(find.text('Finish with unfinished work?'), findsOneWidget);
      expect(find.textContaining('completed 0 of 2 exercises'), findsOneWidget);
      expect(find.text('• Single Arm Row'), findsNWidgets(2));
    },
  );

  // ── The plan (session spec §4 "The plan") ─────────────────────────────────
  //
  // Every action the old card list offered is reached from the plan: its
  // rows (expand, edit a logged set, jump), the drag handles (reorder), the
  // dots (swap, skip, notes, remove, add after, skip a set) and its footer
  // (add, finish).

  testWidgets(
    'the plan lists every exercise with its state and progress',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
          final bench = await builder.addStandalone('Bench Press', sets: 3);
          final plank = await builder.addStandalone(
            'Plank',
            mode: 'timed',
            sets: 3,
            repRangeMin: 45,
            repRangeMax: 45,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 1,
            setIdx: 1,
            circuitExIdx: 0,
            sets: {
              '${squat.exercise.id}': [
                _setJson(weight: 100, reps: 5),
                _setJson(weight: 100, reps: 4),
              ],
              '${bench.exercise.id}': [
                _setJson(weight: 80, reps: 8),
                _setJson(weight: 80, reps: 8),
                _setJson(weight: 80, reps: 8),
              ],
              '${plank.exercise.id}': [
                _setJson(duration: 45),
                _setJson(duration: 45),
                _setJson(duration: 45),
              ],
            },
            items: [
              _standaloneItemJson(squat),
              _standaloneItemJson(bench),
              _standaloneItemJson(plank),
            ],
          );
        },
      );

      await _openPlan(tester);
      expect(find.text('QA Workout'), findsOneWidget);
      expect(find.text('3 of 8 sets · 2 exercises to go'), findsOneWidget);
      expect(_inPlan(find.text('Done · 100 kg × 5, 4')), findsOneWidget);
      expect(_inPlan(find.text('Set 2 of 3 · 80 kg × 8')), findsOneWidget);
      expect(_inPlan(find.text('3 sets · 0:45 hold')), findsOneWidget);
      // Done, current and to-do rows: only the to-do row can be dragged,
      // and the done row has no actions.
      expect(_inPlan(find.byIcon(Icons.drag_handle_rounded)), findsOneWidget);
      expect(find.byTooltip('Back Squat actions'), findsNothing);
      expect(find.byTooltip('Bench Press actions'), findsOneWidget);

      // A done row expands into its logged sets.
      await tester.tap(_inPlan(find.text('Back Squat')));
      await tester.pumpAndSettle();
      expect(find.text('Set 1 · 100 kg × 5'), findsOneWidget);
      expect(find.text('Set 2 · 100 kg × 4'), findsOneWidget);
    },
  );

  testWidgets(
    'reorder: a drag in the plan moves a to-do item, clamped below the done ones',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final a = await builder.addStandalone('Exercise A');
          final b = await builder.addStandalone('Exercise B');
          final c = await builder.addStandalone('Exercise C');
          final d = await builder.addStandalone('Exercise D');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 1,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              for (final e in [a, b, c, d])
                '${e.exercise.id}': [_setJson(weight: 50, reps: 5)],
            },
            items: [for (final e in [a, b, c, d]) _standaloneItemJson(e)],
          );
        },
      );
      expect(find.text('Exercise B'), findsOneWidget);

      await _openPlan(tester);
      expect(_inPlan(find.byIcon(Icons.drag_handle_rounded)), findsNWidgets(2));
      expect(_planOrder(tester), [
        'Exercise A',
        'Exercise B',
        'Exercise C',
        'Exercise D',
      ]);

      // Drag D to the very top: the drop is clamped to the current slot, so
      // A stays done and D becomes the exercise to lift. The sheet shows the
      // new order at once (no snap back).
      final handle = find.descendant(
        of: find.byKey(const ValueKey('plan-item-3')),
        matching: find.byIcon(Icons.drag_handle_rounded),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -40));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(_planOrder(tester), [
        'Exercise A',
        'Exercise D',
        'Exercise B',
        'Exercise C',
      ]);
      expect(_inPlan(find.text('Done · 50 kg × 5')), findsOneWidget);
      expect(_inPlan(find.text('Set 1 of 1')), findsOneWidget);

      // A raw drop index inside the done region (as the list reports it) is
      // clamped too: C to index 0 lands in the current slot.
      tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .onReorder(3, 0);
      await tester.pumpAndSettle();
      expect(_planOrder(tester), [
        'Exercise A',
        'Exercise C',
        'Exercise D',
        'Exercise B',
      ]);
      expect(_inPlan(find.text('Done · 50 kg × 5')), findsOneWidget);

      await _closePlan(tester);
      expect(find.text('Exercise C'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString('workout_progress_100')!) as Map;
      expect(saved['itemIdx'], 1);
    },
  );

  testWidgets(
    'tapping a to-do exercise in the plan jumps to it',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Exercise A');
          await builder.addStandalone('Exercise B');
          await builder.addStandalone('Exercise C');
          return null;
        },
      );
      expect(find.text('Exercise A'), findsOneWidget);

      await _openPlan(tester);
      await tester.tap(_inPlan(find.text('Exercise C')));
      await tester.pumpAndSettle();

      expect(find.byType(PlanSheet), findsNothing);
      expect(find.text('Exercise C'), findsOneWidget);
      await _openPlan(tester);
      expect(_planOrder(tester), ['Exercise C', 'Exercise A', 'Exercise B']);
    },
  );

  testWidgets(
    'skip exercise and skip a set from the plan',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        setupSeconds: 0,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 3);
          final bench = await builder.addStandalone('Bench Press');
          final row = await builder.addStandalone('Barbell Row');
          await builder.addHistory({
            squat.exercise.id: [(50, 5, 0), (50, 5, 0), (50, 5, 0)],
            bench.exercise.id: [(40, 5, 0)],
            row.exercise.id: [(30, 5, 0)],
          });
          return null;
        },
      );

      // Skip set 2 of the exercise being lifted.
      await _openPlan(tester);
      await tester.tap(find.byTooltip('Back Squat actions'));
      await tester.pumpAndSettle();
      expect(find.text('Skip set 1'), findsNothing);
      expect(find.text('Skip set 2'), findsOneWidget);
      expect(find.text('Skip set 3'), findsOneWidget);
      await tester.tap(find.text('Skip set 2'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 4 sets · 3 exercises to go'), findsOneWidget);
      await _closePlan(tester);

      await _tapDone(tester);
      expect(find.text('Set 3 of 3'), findsOneWidget);
      await _pastDoneGuard(tester);
      await _tapDone(tester);
      expect(find.text('Bench Press'), findsOneWidget);

      // Skip the whole exercise being lifted: Lift moves on.
      await _openPlan(tester);
      await tester.tap(find.byTooltip('Bench Press actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip exercise'));
      await tester.pumpAndSettle();
      expect(_inPlan(find.text('Skipped')), findsOneWidget);
      await _closePlan(tester);
      expect(find.text('Barbell Row'), findsOneWidget);

      await _pastDoneGuard(tester);
      await _tapDone(tester);
      await _saveWorkout(tester);
      expect(await _storedRows(harness.db), [
        '1 1 50.0 5 null null null',
        '1 3 50.0 5 null null null',
        '3 1 30.0 5 null null null',
      ]);
    },
  );

  testWidgets(
    'add an exercise from the plan, notes, and remove it again',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Back Squat');
          await builder.addLibraryExercise('Cable Fly');
          return null;
        },
      );

      await _openPlan(tester);
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cable Fly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Just for this workout'));
      await tester.pumpAndSettle();
      expect(_planOrder(tester), ['Back Squat', 'Cable Fly']);

      await tester.tap(find.byTooltip('Cable Fly actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(find.text('Exercise notes'), findsOneWidget);
      expect(find.text('No notes yet.'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsOneWidget);

      await tester.tap(find.byTooltip('Cable Fly actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Just for this workout'));
      await tester.pumpAndSettle();
      expect(_planOrder(tester), ['Back Squat']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing a logged set from the plan updates it, shows no overlay and lists the new best',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final squat = await builder.addStandalone('Back Squat', sets: 2);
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
          );
        },
      );

      await _openPlan(tester);
      await tester.tap(_inPlan(find.text('Back Squat')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set 1 · 100 kg × 5'));
      await tester.pumpAndSettle();
      expect(find.text('Edit set 1'), findsOneWidget);
      await tester.enterText(_textFieldByLabel('Weight (kg)'), '110');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('NEW PR'), findsNothing);
      expect(find.text('Set 1 · 110 kg × 5'), findsOneWidget);
      expect(_inPlan(find.text('Set 2 of 2 · 110 kg × 5')), findsOneWidget);
      await _closePlan(tester);

      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      expect(find.text('1 new best · Back Squat 110 kg × 5'), findsOneWidget);
      await _saveWorkout(tester);
      expect(await _storedRows(harness.db), [
        '1 1 110.0 5 null null null',
        '1 2 100.0 5 null null null',
      ]);
    },
  );

  testWidgets(
    'swapping an exercise from the plan keeps target RIR visible and computes the suggestion and sets',
    (tester) async {
      late Exercise variantB;
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final exA = await builder.addStandalone(
            'Tricep Pushdowns',
            sets: 2,
            repRangeMin: 8,
            repRangeMax: 12,
            targetRir: 2.0,
          );
          variantB = await builder.addLibraryExercise('V-Bar Tricep Pushdowns');
          await builder.addVariation(exA.exercise.id, variantB.id);

          // Prior history for Variation B (30 kg × 10 @ RIR 2 → add a rep).
          final priorSession = await builder.db.sessionsDao.insertSession(
            WorkoutSessionsCompanion.insert(
              wodTemplateId: Value(builder.wodId),
              date: DateTime(2026, 11, 24, 18, 0),
              workoutName: 'QA Workout',
            ),
          );
          for (final n in [1, 2]) {
            await builder.db.setsDao.insertSet(
              WorkoutSetsCompanion.insert(
                sessionId: priorSession,
                exerciseId: variantB.id,
                setNumber: n,
                weightKg: 30.0,
                reps: 10,
                rir: const Value(2.0),
              ),
            );
          }
          return null;
        },
      );

      expect(find.textContaining('target RIR 2'), findsOneWidget);

      await _openPlan(tester);
      await tester.tap(find.byTooltip('Tricep Pushdowns actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swap exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('V-Bar Tricep Pushdowns'));
      await tester.pumpAndSettle();
      expect(_planOrder(tester), ['V-Bar Tricep Pushdowns']);
      await _closePlan(tester);

      expect(find.text('V-Bar Tricep Pushdowns'), findsOneWidget);
      expect(find.textContaining('target RIR 2'), findsOneWidget);
      expect(find.text('Suggested: 30 kg × 11 · add reps'), findsOneWidget);
      expect(await _savedSetsForAsync(variantB.id), [
        {'w': 30.0, 'r': 11, 'd': 0},
        {'w': 30.0, 'r': 11, 'd': 0},
      ]);
    },
  );

  testWidgets(
    'Lift shows the last time of the exercise itself after a session done as a variation',
    (tester) async {
      // The old card's "Last" panel (variation tabs) has no place in the
      // loop: Lift shows one line of history (spec §4). It is the exercise's
      // own last time in this workout, not the variation done since.
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final exA = await builder.addStandalone(
            'Tricep Pushdowns',
            sets: 2,
            repRangeMin: 10,
            repRangeMax: 12,
          );
          final variantB = await builder.addLibraryExercise(
            'Rope Tricep Pushdowns',
          );
          await builder.addVariation(exA.exercise.id, variantB.id);
          final s1 = await builder.db.sessionsDao.insertSession(
            WorkoutSessionsCompanion.insert(
              wodTemplateId: Value(builder.wodId),
              date: DateTime(2026, 11, 18, 17, 0),
              workoutName: 'QA Workout',
            ),
          );
          await builder.db.setsDao.insertSet(
            WorkoutSetsCompanion.insert(
              sessionId: s1,
              exerciseId: exA.exercise.id,
              setNumber: 1,
              weightKg: 32.5,
              reps: 10,
            ),
          );
          final s2 = await builder.db.sessionsDao.insertSession(
            WorkoutSessionsCompanion.insert(
              wodTemplateId: Value(builder.wodId),
              date: DateTime(2026, 11, 25, 17, 0),
              workoutName: 'QA Workout',
            ),
          );
          await builder.db.setsDao.insertSet(
            WorkoutSetsCompanion.insert(
              sessionId: s2,
              exerciseId: variantB.id,
              setNumber: 1,
              weightKg: 27.5,
              reps: 12,
            ),
          );
          return null;
        },
      );

      expect(find.text('Tricep Pushdowns'), findsOneWidget);
      expect(find.text('Last time 32.5 kg × 10'), findsOneWidget);
      expect(find.textContaining('27.5'), findsNothing);
    },
  );

  // ── Circuits in the plan ──────────────────────────────────────────────────

  testWidgets(
    'removing circuit exercises keeps neighbors, drops empty circuit, and finish works',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit('Removal Circuit', [
            'Air Squat',
            'Push-up',
            'Sit-up',
          ], rounds: 1);
          final finisher = await builder.addStandalone('Cool Down Walk');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              for (final entry in circuit.exercises)
                '${entry.exercise.id}': [_setJson(weight: 10, reps: 10)],
              '${finisher.exercise.id}': [_setJson(weight: 5, reps: 10)],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
              _standaloneItemJson(finisher),
            ],
          );
        },
      );

      await _openPlan(tester);
      await _removeCircuitExerciseByName(tester, 'Push-up');
      expect(_inPlan(find.text('Air Squat')), findsOneWidget);
      expect(_inPlan(find.text('Push-up')), findsNothing);
      expect(_inPlan(find.text('Sit-up')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _removeCircuitExerciseByName(tester, 'Air Squat');
      expect(_inPlan(find.text('Air Squat')), findsNothing);
      expect(_inPlan(find.text('Sit-up')), findsOneWidget);
      expect(_inPlan(find.text('Removal Circuit')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _removeCircuitExerciseByName(tester, 'Sit-up');
      expect(_inPlan(find.text('Removal Circuit')), findsNothing);
      expect(_inPlan(find.text('Sit-up')), findsNothing);
      expect(_planOrder(tester), ['Cool Down Walk']);
      expect(tester.takeException(), isNull);
      await _closePlan(tester);

      expect(find.text('Cool Down Walk'), findsOneWidget);
      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      await _saveWorkout(tester);
      expect(await _sessionCount(harness.db), 1);
      expect(await _storedRows(harness.db), ['4 1 5.0 10 null null null']);
    },
  );

  testWidgets(
    'removing a done station of the current circuit keeps the logged sets of the others',
    (tester) async {
      // Done items carry no actions in the plan, so this removes a station
      // whose round is logged from the circuit still being lifted.
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit('Summary Circuit', [
            'Power Clean',
            'Front Squat',
            'Jerk',
          ], rounds: 1);
          final cooldown = await builder.addStandalone('Cooldown Walk');
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 2,
            sets: {
              '${circuit.exercises[0].exercise.id}': [
                _setJson(weight: 60, reps: 3),
              ],
              '${circuit.exercises[1].exercise.id}': [
                _setJson(weight: 70, reps: 3),
              ],
              '${circuit.exercises[2].exercise.id}': [
                _setJson(weight: 65, reps: 3),
              ],
              '${cooldown.exercise.id}': [_setJson()],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
              _standaloneItemJson(cooldown, skipped: true),
            ],
          );
        },
      );
      await _openPlan(tester);
      await _removeCircuitExerciseByName(tester, 'Front Squat');
      await _closePlan(tester);
      expect(find.text('Jerk'), findsWidgets);

      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      expect(_finishStat(tester, 'Sets'), '2');
      expect(find.text('Front Squat'), findsNothing);
      await _saveWorkout(tester);

      expect(await _sessionCount(harness.db), 1);
      expect(await _setCount(harness.db), 2);
      expect(await _setCountForExerciseName(harness.db, 'Front Squat'), 0);
    },
  );

  testWidgets(
    'removing the active circuit exercise lands on a valid neighbor',
    (tester) async {
      final harness = await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit('Active Removal Circuit', [
            'Step-up',
            'Lunge',
            'Box Jump',
          ], rounds: 1);
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 1,
            sets: {
              '${circuit.exercises[0].exercise.id}': [
                _setJson(weight: 20, reps: 8),
              ],
              '${circuit.exercises[1].exercise.id}': [
                _setJson(weight: 20, reps: 8),
              ],
              '${circuit.exercises[2].exercise.id}': [_setJson()],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );
      expect(find.text('Lunge'), findsWidgets);

      await _openPlan(tester);
      await _removeCircuitExerciseByName(tester, 'Lunge');
      await _closePlan(tester);
      expect(find.text('Lunge'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CircuitStrip),
          matching: find.text('Box Jump'),
        ),
        findsOneWidget,
      );
      expect(find.text('Log 0 kg × 0'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tapDone(tester);
      expect(find.byType(FinishView), findsOneWidget);
      await _saveWorkout(tester);
      expect(await _sessionCount(harness.db), 1);
    },
  );

  testWidgets(
    'circuit exercise swap sheet exposes variations and regenerates set data',
    (tester) async {
      late Exercise weightedVariation;
      late Exercise timedVariation;
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit(
            'Swap Circuit',
            ['Bench Press', 'Plank'],
            rounds: 2,
            timedExerciseNames: {'Plank'},
            repRangeMin: 30,
            repRangeMax: 30,
          );
          weightedVariation = await builder.addLibraryExercise(
            'Dumbbell Bench Press',
          );
          timedVariation = await builder.addLibraryExercise(
            'Side Plank',
            isTimed: true,
          );
          await builder.addVariation(
            circuit.exercises[0].exercise.id,
            weightedVariation.id,
          );
          await builder.addVariation(
            circuit.exercises[1].exercise.id,
            timedVariation.id,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              '${circuit.exercises[0].exercise.id}': [
                _setJson(weight: 80, reps: 8),
                _setJson(weight: 82.5, reps: 8),
              ],
              '${circuit.exercises[1].exercise.id}': [
                _setJson(duration: 30),
                _setJson(duration: 35),
              ],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );

      await _openPlan(tester);
      await tester.tap(find.byTooltip('Bench Press actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swap exercise'));
      await tester.pumpAndSettle();
      expect(find.text('Similar movements for Bench Press'), findsOneWidget);
      expect(find.text('Dumbbell Bench Press'), findsOneWidget);
      expect(find.text('Weighted'), findsOneWidget);
      expect(find.text('Other exercise…'), findsOneWidget);

      await tester.tap(find.text('Dumbbell Bench Press'));
      await tester.pumpAndSettle();
      expect(_inPlan(find.text('Bench Press')), findsNothing);
      expect(_inPlan(find.text('Dumbbell Bench Press')), findsOneWidget);
      expect(await _savedSetsForAsync(weightedVariation.id), [
        {'w': 0.0, 'r': 0, 'd': 0},
        {'w': 0.0, 'r': 0, 'd': 0},
      ]);

      await tester.tap(find.byTooltip('Plank actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swap exercise'));
      await tester.pumpAndSettle();
      expect(find.text('Side Plank'), findsOneWidget);
      expect(find.text('Timed'), findsOneWidget);
      expect(find.text('Other exercise…'), findsOneWidget);

      await tester.tap(find.text('Side Plank'));
      await tester.pumpAndSettle();
      expect(_inPlan(find.text('Plank')), findsNothing);
      expect(_inPlan(find.text('Side Plank')), findsOneWidget);
      expect(await _savedSetsForAsync(timedVariation.id), [
        {'w': 0.0, 'r': 0, 'd': 0},
        {'w': 0.0, 'r': 0, 'd': 0},
      ]);
      await _closePlan(tester);
      expect(find.text('Dumbbell Bench Press'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'done circuit rounds can be edited from the plan while the round being lifted cannot',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit(
            'Edit Circuit',
            ['Barbell Row', 'Hollow Hold'],
            rounds: 2,
            timedExerciseNames: {'Hollow Hold'},
            repRangeMin: 30,
            repRangeMax: 30,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 1,
            circuitExIdx: 0,
            sets: {
              '${circuit.exercises[0].exercise.id}': [
                _setJson(weight: 80, reps: 5),
                _setJson(weight: 82.5, reps: 5),
              ],
              '${circuit.exercises[1].exercise.id}': [
                _setJson(duration: 30),
                _setJson(duration: 0),
              ],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );

      await _openPlan(tester);
      expect(_inPlan(find.text('Round 2 of 2')), findsOneWidget);
      await tester.tap(_inPlan(find.text('Barbell Row')));
      await tester.pumpAndSettle();
      expect(find.text('Round 1 · 80 kg × 5'), findsOneWidget);
      expect(find.textContaining('Round 2 ·'), findsNothing);
      await tester.tap(_inPlan(find.text('Hollow Hold')));
      await tester.pumpAndSettle();
      expect(find.text('Round 1 · 0:30'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a logged circuit round edited from the plan saves its values with no overlay',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit(
            'Save Edit Circuit',
            ['Barbell Row', 'Hollow Hold'],
            rounds: 2,
            timedExerciseNames: {'Hollow Hold'},
            repRangeMin: 30,
            repRangeMax: 30,
          );
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 1,
            circuitExIdx: 0,
            sets: {
              '${circuit.exercises[0].exercise.id}': [
                _setJson(weight: 80, reps: 5),
                _setJson(weight: 82.5, reps: 5),
              ],
              '${circuit.exercises[1].exercise.id}': [
                _setJson(duration: 30),
                _setJson(duration: 0),
              ],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );

      await _openPlan(tester);
      await tester.tap(_inPlan(find.text('Barbell Row')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Round 1 · 80 kg × 5'));
      await tester.pumpAndSettle();
      expect(find.text('Edit round 1'), findsOneWidget);
      await tester.enterText(_textFieldByLabel('Weight (kg)'), '90');
      await tester.enterText(_textFieldByLabel('Reps'), '6');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('NEW PR'), findsNothing);
      expect(find.text('Round 1 · 90 kg × 6'), findsOneWidget);

      await tester.tap(_inPlan(find.text('Hollow Hold')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Round 1 · 0:30'));
      await tester.pumpAndSettle();
      expect(find.text('Edit round 1'), findsOneWidget);
      await tester.enterText(_textFieldByLabel('Duration (seconds)'), '45');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Round 1 · 0:45'), findsOneWidget);
      expect(find.text('NEW PR'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'circuit-level actions add after circuit, skip circuit, remove circuit, and omit swap',
    (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          final circuit = await builder.addCircuit('Action Circuit', [
            'Bear Crawl',
            'Jumping Jack',
          ], rounds: 1);
          await builder.addLibraryExercise('Battle Ropes', isTimed: true);
          return _SavedProgress(
            wodId: builder.wodId,
            itemIdx: 0,
            setIdx: 0,
            circuitExIdx: 0,
            sets: {
              for (final entry in circuit.exercises)
                '${entry.exercise.id}': [_setJson()],
            },
            items: [
              {'type': 'circuit', 'groupId': circuit.groupId, 'skipped': false},
            ],
          );
        },
      );

      await _openPlan(tester);
      await tester.tap(find.byTooltip('Action Circuit actions'));
      await tester.pumpAndSettle();
      expect(find.text('Add exercise'), findsNWidgets(2));
      expect(find.text('Skip circuit'), findsOneWidget);
      expect(find.text('Remove circuit'), findsOneWidget);
      expect(find.text('Swap exercise'), findsNothing);

      await tester.tap(find.byType(ActionTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Battle Ropes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Just for this workout'));
      await tester.pumpAndSettle();
      expect(_planOrder(tester), ['Action Circuit', 'Battle Ropes']);

      await tester.tap(find.byTooltip('Action Circuit actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip circuit'));
      await tester.pumpAndSettle();
      expect(_inPlan(find.text('Skipped')), findsOneWidget);
      expect(find.text('0 of 3 sets · 1 exercise to go'), findsOneWidget);

      await tester.tap(find.byTooltip('Action Circuit actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove circuit'));
      await tester.pumpAndSettle();
      expect(_planOrder(tester), ['Battle Ropes']);
      expect(_inPlan(find.text('Bear Crawl')), findsNothing);
      await _closePlan(tester);
      expect(find.text('Battle Ropes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  group('exercise figures', () {
    // "bench_press" is a catalog key with a drawn figure; a custom exercise
    // shows it through "moves like" (motion_key).
    const figureKey = 'bench_press';

    Finder figureIn(Type view) => find.descendant(
      of: find.byType(view).first,
      matching: find.byType(MotionFigure),
    );

    testWidgets('Lift shows the figure and a tap opens it large', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Bench', sets: 2, motionKey: figureKey);
          return null;
        },
      );
      expect(figureIn(LiftView), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Show how Bench moves').first);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AppSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppSheet),
          matching: find.byType(MotionFigure),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an exercise with nothing to show gets no figure tile', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Bench', sets: 2);
          return null;
        },
      );
      expect(find.byType(LiftView), findsWidgets);
      expect(find.byType(ExerciseMedia), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Show how')), findsNothing);
    });

    testWidgets('the rest before a new exercise and its set-up show the '
        'next figure', (tester) async {
      await _pumpActiveSession(
        tester,
        restSeconds: 60,
        configure: (builder) async {
          await builder.addStandalone('Squat', restSeconds: null);
          await builder.addStandalone('Bench', motionKey: figureKey);
          return null;
        },
      );
      // Squat has no figure.
      expect(find.byType(MotionFigure), findsNothing);
      await _tapDone(tester);
      expect(find.byType(RestView), findsWidgets);
      expect(figureIn(RestView), findsOneWidget);

      await tester.tap(find.text('Skip to set-up').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SetUpView), findsWidgets);
      expect(figureIn(SetUpView), findsOneWidget);
    });

    testWidgets('Hold shows the figure without its own tap target', (
      tester,
    ) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone(
            'Plank',
            isTimed: true,
            repRangeMin: 30,
            repRangeMax: 30,
            motionKey: figureKey,
          );
          return null;
        },
      );
      await tester.tap(find.text('Start'));
      for (var i = 0; i < 40 && find.byType(HoldView).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(HoldView), findsWidgets);
      expect(figureIn(HoldView), findsOneWidget);
      expect(find.bySemanticsLabel('Show how Plank moves'), findsNothing);
    });

    testWidgets('plan rows show still thumbnails', (tester) async {
      await _pumpActiveSession(
        tester,
        configure: (builder) async {
          await builder.addStandalone('Bench', motionKey: figureKey);
          await builder.addStandalone('Squat');
          return null;
        },
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(SessionTopBar).first,
              matching: find.byType(InkWell),
            )
            .last,
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final inPlan = find.descendant(
        of: find.byType(PlanSheet),
        matching: find.byType(MotionFigure),
      );
      expect(inPlan, findsOneWidget);
      expect(tester.widget<MotionFigure>(inPlan).animate, isFalse);
    });
  });
}

Future<_Harness> _pumpActiveSession(
  WidgetTester tester, {
  required Future<_SavedProgress?> Function(_WorkoutBuilder builder) configure,
  bool autoResume = true,
  int restSeconds = 0,
  int setupSeconds = 60,
  Size size = const Size(1200, 1600),
  bool start = true,
  bool pushed = false,
  bool reduceMotion = false,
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
        builder: reduceMotion
            ? (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              )
            : null,
        home: pushed
            ? Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ActiveSessionScreen(
                            result: builder.result(),
                            autoResume: autoResume,
                          ),
                        ),
                      ),
                      child: const Text('Open session'),
                    ),
                  ),
                ),
              )
            : ActiveSessionScreen(
                result: builder.result(),
                autoResume: autoResume,
              ),
      ),
    ),
  );
  if (pushed) {
    await tester.tap(find.text('Open session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  // Wait for the load (history, PRs, saved progress) without settling: a
  // resumed rest animates its level.
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  await tester.pump();
  // A new session opens on Ready: press Start, as the lifter does.
  if (start && _readyPrimary('Start').evaluate().isNotEmpty) {
    await _pressStart(tester);
  }

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
    await tester.binding.setSurfaceSize(null);
  });

  return _Harness(db, wakeLock);
}

/// Ready's primary button with [label] ("Start", "Resume").
Finder _readyPrimary(String label) => find.descendant(
  of: find.byType(ReadyView),
  matching: find.text(label),
);

/// Presses Start (or Resume) on Ready and waits out the double-tap guard,
/// so the next tap on Done counts.
Future<void> _pressStart(WidgetTester tester, {String label = 'Start'}) async {
  await tester.tap(_readyPrimary(label).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Pumps past the chalk's rise after Start or Resume (an animation is done
/// only once its time has passed), and the frame that swaps the view.
Future<void> _pastRise(WidgetTester tester) async {
  await tester.pump(AppMotion.rise + const Duration(milliseconds: 16));
  await tester.pump();
}

/// The top bar's elapsed time (the flood may build the bar twice).
String _elapsed(WidgetTester tester) =>
    tester.widget<SessionTopBar>(find.byType(SessionTopBar).first).elapsed;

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

/// Opens the plan from the top bar's plan button.
Future<void> _openPlan(WidgetTester tester) async {
  await tester.tap(
    find
        .descendant(
          of: find.byType(SessionTopBar).first,
          matching: find.byType(InkWell),
        )
        .last,
  );
  await tester.pumpAndSettle();
  expect(find.byType(PlanSheet), findsOneWidget);
}

Future<void> _closePlan(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
  expect(find.byType(PlanSheet), findsNothing);
}

/// "Finish workout" in the plan.
Future<void> _finishFromPlan(WidgetTester tester) async {
  await _openPlan(tester);
  await tester.tap(find.text('Finish workout'));
  await tester.pumpAndSettle();
}

/// "Save workout" on Finish.
Future<void> _saveWorkout(WidgetTester tester) async {
  await tester.tap(find.text('Save workout'));
  await tester.pump();
  await tester.pumpAndSettle();
}

Finder _inPlan(Finder finder) =>
    find.descendant(of: find.byType(PlanSheet), matching: finder);

/// The plan's item names, top to bottom.
List<String> _planOrder(WidgetTester tester) {
  final sheet = tester.widget<PlanSheet>(find.byType(PlanSheet));
  return [for (final i in sheet.items) i.name];
}

/// The numeral under [label] in the Finish view's stats.
String _finishStat(WidgetTester tester, String label) {
  final column = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  // The numeral counts up from zero (R5); read the value it ends on.
  final count = find.descendant(of: column, matching: find.byType(CountUp));
  if (count.evaluate().isNotEmpty) {
    final c = tester.widget<CountUp>(count.first);
    return c.format(c.value);
  }
  final texts = tester.widgetList<Text>(
    find.descendant(of: column, matching: find.byType(Text)),
  );
  return texts.last.data!;
}

Future<void> _removeCircuitExerciseByName(
  WidgetTester tester,
  String exerciseName,
) async {
  await tester.tap(find.byTooltip('$exerciseName actions'));
  await tester.pumpAndSettle();
  final remove = find.text('Remove from circuit');
  if (remove.evaluate().isNotEmpty) {
    await tester.tap(remove);
  } else {
    await tester.tap(find.text('Remove (last · removes circuit)'));
  }
  await tester.pumpAndSettle();
}

Finder _textFieldByLabel(String label) =>
    find.byKey(ValueKey('edit-set-$label'));

Future<List<Map<String, Object?>>> _savedSetsForAsync(int exerciseId) async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('workout_progress_100');
  expect(raw, isNotNull);
  final saved = jsonDecode(raw!) as Map<String, dynamic>;
  // Sets are saved per slot (#41); find the slot holding this exercise.
  final slot = [
    for (final item in saved['items'] as List)
      for (final s in (item as Map)['slots'] as List? ?? const [])
        if ((s as Map)['e'] == exerciseId) s['t'],
  ].single;
  final sets = (saved['sets'] as Map<String, dynamic>)['$slot'] as List;
  return sets
      .map((set) => Map<String, Object?>.from(set as Map))
      .toList(growable: false);
}

Future<int> _setCountForExerciseName(
  AppDatabase db,
  String exerciseName,
) async {
  final row = await db
      .customSelect(
        '''
        SELECT COUNT(*) AS count
        FROM workout_sets ws
        JOIN exercises e ON e.id = ws.exercise_id
        WHERE e.name = ?
        ''',
        variables: [Variable.withString(exerciseName)],
      )
      .getSingle();
  return row.read<int>('count');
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
  final int? savedAtMs;
  final int? startedAtMs;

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
    this.savedAtMs,
    this.startedAtMs,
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
    'savedAt': savedAtMs ?? DateTime(2026, 9, 4, 12).millisecondsSinceEpoch,
    'stage': ?stage,
    'stageEndsAt': ?stageEndsAtMs,
    'startedAt': ?startedAtMs,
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
    String? motionKey,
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
      motionKey: motionKey,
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
    String? motionKey,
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
              motionKey: Value(motionKey),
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
        motionKey: motionKey,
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

final _notifications = _RecordingNotifications();

/// A notification shown through the fake platform.
typedef _Shown = ({
  int id,
  String? title,
  String? body,
  AndroidNotificationDetails? details,
});

/// Stands in for the Android plugin: records what is shown and scheduled,
/// and talks to no platform channel.
class _RecordingNotifications extends AndroidFlutterLocalNotificationsPlugin {
  final List<_Shown> shown = [];
  final List<int> scheduledIds = [];

  void reset() {
    shown.clear();
    scheduledIds.clear();
  }

  /// The latest workout-status notification (id 2001).
  _Shown? get workoutStatus => shown.where((n) => n.id == 2001).lastOrNull;

  @override
  Future<bool> initialize(
    AndroidInitializationSettings initializationSettings, {
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel notificationChannel,
  ) async {}

  @override
  Future<bool?> requestNotificationsPermission() async => true;

  @override
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<void> show(
    int id,
    String? title,
    String? body, {
    AndroidNotificationDetails? notificationDetails,
    String? payload,
  }) async {
    shown.add((id: id, title: title, body: body, details: notificationDetails));
  }

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    AndroidNotificationDetails? notificationDetails, {
    required AndroidScheduleMode scheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    scheduledIds.add(id);
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    scheduledIds.remove(id);
  }
}
