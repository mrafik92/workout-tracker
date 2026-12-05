import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart'
    show FlutterLocalNotificationsPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/next_wod_result.dart';
import 'package:workout_tracker/models/weight_suggestion.dart';
import 'package:workout_tracker/models/wod_item.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/log/active_session_screen.dart';
import 'package:workout_tracker/screens/log/widgets/finish_view.dart';
import 'package:workout_tracker/screens/log/widgets/ready_view.dart';
import 'package:workout_tracker/services/notification_service.dart';
import 'package:workout_tracker/services/screen_wake_lock.dart';

/// Fasting F7 (spec §5.4, §6.6): the session saves `fastedMinutes` from its
/// start, and Ready shows the "Fasted 16 h" / "Fast day" stat, both only
/// with the fasting flag on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterLocalNotificationsPlatform.instance = _QuietNotifications();
    await NotificationService.init();
  });

  group('saving a session', () {
    testWidgets('writes the minutes into the fast running at the start', (
      tester,
    ) async {
      final db = await _pumpSession(
        tester,
        flagOn: true,
        seed: (db) => _startFast(db, DateTime.now().subtract(_h(16))),
      );
      await _pressStart(tester);
      await _logSetAndSave(tester);

      final minutes = await _savedFastedMinutes(db);
      // 16 h before Start, give or take the test's own minute.
      expect(minutes, inInclusiveRange(16 * 60, 16 * 60 + 1));
      await _unmount(tester);
    });

    testWidgets('writes null when no fast is running', (tester) async {
      final db = await _pumpSession(tester, flagOn: true);
      await _pressStart(tester);
      await _logSetAndSave(tester);
      expect(await _sessionCount(db), 1);
      expect(await _savedFastedMinutes(db), isNull);
      await _unmount(tester);
    });

    testWidgets('writes null with the flag off, even during a fast', (
      tester,
    ) async {
      final db = await _pumpSession(
        tester,
        flagOn: false,
        seed: (db) => _startFast(db, DateTime.now().subtract(_h(16))),
      );
      await _pressStart(tester);
      await _logSetAndSave(tester);
      expect(await _sessionCount(db), 1);
      expect(await _savedFastedMinutes(db), isNull);
      await _unmount(tester);
    });

    testWidgets('a resumed session uses its original start', (tester) async {
      final now = DateTime.now();
      // The fast ran from 20 h ago until 1 h ago; the workout started 2 h
      // ago and resumes now, after the fast has ended.
      final db = await _pumpSession(
        tester,
        flagOn: true,
        autoResume: true,
        seed: (db) async {
          final id = await _startFast(db, now.subtract(_h(20)));
          await db.fastingDao.endFast(id, now.subtract(_h(1)));
        },
        savedProgress: (exerciseId) => {
          'itemIdx': 0,
          'setIdx': 1,
          'circuitExIdx': 0,
          'sets': {
            '$exerciseId': [
              {'w': 100, 'r': 5, 'd': 0},
              {'w': 100, 'r': 5, 'd': 0},
            ],
          },
          'items': [
            {
              'type': 'standalone',
              'exerciseId': exerciseId,
              'isAdHoc': false,
              'skipped': false,
              'skippedSets': <int>[],
            },
          ],
          'savedAt': now
              .subtract(const Duration(minutes: 5))
              .millisecondsSinceEpoch,
          'stage': 'lift',
          'startedAt': now.subtract(_h(2)).millisecondsSinceEpoch,
        },
        sets: 2,
      );
      await _logSetAndSave(tester);
      expect(await _savedFastedMinutes(db), 18 * 60);
      await _unmount(tester);
    });
  });

  group('Ready', () {
    testWidgets('shows "Fasted 16 h" as a fourth stat during a fast', (
      tester,
    ) async {
      await _pumpSession(
        tester,
        flagOn: true,
        seed: (db) => _startFast(
          db,
          DateTime.now().subtract(_h(16) + const Duration(minutes: 20)),
        ),
      );
      final stats = _readyStats(tester);
      expect(stats.map((s) => s.label), [
        'Exercises',
        'Sets',
        'Minutes, about',
        'Fasted',
      ]);
      expect(stats.last.value, '16 h');
      expect(find.text('16 h'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });

    testWidgets('shows "Fast day" on a fast day with no timed fast', (
      tester,
    ) async {
      await _pumpSession(
        tester,
        flagOn: true,
        seed: (db) => db.fastingDao.upsertFastingDay(
          day: DateTime.now(),
          type: 'water',
          kcalTarget: 0,
          status: 'done',
        ),
      );
      final stats = _readyStats(tester);
      expect(stats, hasLength(4));
      expect(stats.last.label, 'Today');
      expect(stats.last.value, 'Fast day');
      await _unmount(tester);
    });

    testWidgets('keeps three stats when not fasting', (tester) async {
      await _pumpSession(tester, flagOn: true);
      expect(_readyStats(tester), hasLength(3));
      await _unmount(tester);
    });

    testWidgets('keeps three stats with the flag off, even during a fast', (
      tester,
    ) async {
      await _pumpSession(
        tester,
        flagOn: false,
        seed: (db) => _startFast(db, DateTime.now().subtract(_h(16))),
      );
      expect(_readyStats(tester).map((s) => s.label), [
        'Exercises',
        'Sets',
        'Minutes, about',
      ]);
      expect(find.text('Fasted'), findsNothing);
      await _unmount(tester);
    });

    testWidgets('four stats fit a narrow phone', (tester) async {
      await _pumpSession(
        tester,
        flagOn: true,
        size: const Size(320, 640),
        seed: (db) => _startFast(db, DateTime.now().subtract(_h(16))),
      );
      expect(_readyStats(tester), hasLength(4));
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });
  });
}

Duration _h(int hours) => Duration(hours: hours);

/// Unmounts the session inside the test, so drift's stream-close timers run
/// before the test ends.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

Future<int> _startFast(AppDatabase db, DateTime startedAt) => db.fastingDao
    .startFast(startedAt: startedAt, targetMinutes: 16 * 60, protocol: '16_8');

List<ReadyStat> _readyStats(WidgetTester tester) =>
    tester.widget<ReadyView>(find.byType(ReadyView).first).stats;

Future<void> _pressStart(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: find.byType(ReadyView), matching: find.text('Start')),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Logs the current (last) set with Done and saves on Finish.
Future<void> _logSetAndSave(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.byType(FinishView), findsWidgets);
  await tester.tap(find.text('Save workout'));
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<int?> _savedFastedMinutes(AppDatabase db) async {
  final sessions = await db.sessionsDao.getAllSessions();
  expect(sessions, hasLength(1));
  return sessions.single.fastedMinutes;
}

Future<int> _sessionCount(AppDatabase db) async =>
    (await db.sessionsDao.getAllSessions()).length;

/// A one-exercise workout ("Back Squat", [sets] sets, no rest) on Ready.
Future<AppDatabase> _pumpSession(
  WidgetTester tester, {
  required bool flagOn,
  Future<void> Function(AppDatabase db)? seed,
  Map<String, Object?> Function(int exerciseId)? savedProgress,
  bool autoResume = false,
  int sets = 1,
  Size size = const Size(1200, 1600),
}) async {
  await tester.binding.setSurfaceSize(size);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final result = await _seedWorkout(db, sets: sets);
  if (seed != null) await seed(db);
  final exerciseId = result.items
      .whereType<StandaloneWodExercise>()
      .single
      .entry
      .exercise
      .id;
  SharedPreferences.setMockInitialValues({
    if (flagOn) 'feature_flag_fasting': true,
    if (savedProgress != null)
      'workout_progress_${result.wodTemplate.id}': jsonEncode(
        savedProgress(exerciseId),
      ),
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        screenWakeLockProvider.overrideWithValue(FakeScreenWakeLock()),
      ],
      child: MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: ActiveSessionScreen(result: result, autoResume: autoResume),
      ),
    ),
  );
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  // The flag (prefs) and the fasting streams arrive after the first frame.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }

  addTearDown(() async {
    await db.close();
    await tester.binding.setSurfaceSize(null);
  });
  return db;
}

Future<NextWodResult> _seedWorkout(AppDatabase db, {required int sets}) async {
  await db
      .into(db.programs)
      .insert(
        ProgramsCompanion.insert(
          id: const Value(1),
          name: 'QA Program',
          status: const Value(0),
        ),
      );
  await db
      .into(db.programPhases)
      .insert(
        ProgramPhasesCompanion.insert(
          id: const Value(10),
          programId: 1,
          phaseNumber: 1,
          name: 'Base',
          durationWeeks: 4,
        ),
      );
  await db
      .into(db.wodTemplates)
      .insert(
        WodTemplatesCompanion.insert(
          id: const Value(100),
          phaseId: const Value(10),
          wodNumber: 1,
          name: 'QA Workout',
          restSeconds: const Value(0),
          setupSeconds: const Value(0),
        ),
      );
  await db
      .into(db.exercises)
      .insert(
        ExercisesCompanion.insert(
          id: const Value(1),
          name: 'Back Squat',
          category: const Value('Strength'),
          trackingMode: const Value('weighted_reps'),
        ),
      );
  await db
      .into(db.wodTemplateExercises)
      .insert(
        WodTemplateExercisesCompanion.insert(
          id: const Value(1000),
          wodTemplateId: 100,
          exerciseId: 1,
          sortOrder: 0,
          targetSets: Value(sets),
          repRangeMin: const Value(5),
          repRangeMax: const Value(8),
          restSeconds: const Value(0),
          restBetweenSetsSeconds: const Value(0),
        ),
      );
  final te = await (db.select(
    db.wodTemplateExercises,
  )..where((t) => t.id.equals(1000))).getSingle();
  final exercise = await (db.select(
    db.exercises,
  )..where((e) => e.id.equals(1))).getSingle();
  final wod = await (db.select(
    db.wodTemplates,
  )..where((w) => w.id.equals(100))).getSingle();
  final program = await (db.select(
    db.programs,
  )..where((p) => p.id.equals(1))).getSingle();
  final phase = await (db.select(
    db.programPhases,
  )..where((p) => p.id.equals(10))).getSingle();
  return NextWodResult(
    program: program,
    phase: phase,
    phaseIndex: 1,
    totalPhases: 1,
    wodTemplate: wod,
    weekNumberInProgram: 1,
    totalProgramWeeks: 4,
    items: [
      StandaloneWodExercise(
        entry: WodExerciseEntry(
          templateExercise: te,
          exercise: exercise,
          suggestion: WeightSuggestion.noHistory,
        ),
        restSeconds: 0,
      ),
    ],
  );
}

/// Stands in for the Android plugin and talks to no platform channel.
class _QuietNotifications extends AndroidFlutterLocalNotificationsPlugin {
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
  }) async {}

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
  }) async {}

  @override
  Future<void> cancel(int id, {String? tag}) async {}
}
