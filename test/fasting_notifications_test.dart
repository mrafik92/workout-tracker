import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart'
    show FlutterLocalNotificationsPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_notifications_provider.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/services/notification_service.dart';

const _goal = NotificationService.fastGoalReachedId; // 3002
const _start = NotificationService.fastStartReminderId; // 3003

final _notifications = _RecordingNotifications();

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

  final now = DateTime(2026, 12, 5, 21, 0);
  const timedSchedule = FastingSchedule(
    protocol: FastingProtocol.sixteenEight,
    startMinuteOfDay: 20 * 60,
  );
  FastSpan fast({required DateTime startedAt, int targetMinutes = 16 * 60}) =>
      FastSpan(
        id: 1,
        startedAt: startedAt,
        targetMinutes: targetMinutes,
        protocol: FastingProtocol.sixteenEight,
      );

  group('fastTargetLabel', () {
    test('hours, hours and minutes, minutes', () {
      expect(fastTargetLabel(16 * 60), '16 h');
      expect(fastTargetLabel(16 * 60 + 30), '16 h 30 min');
      expect(fastTargetLabel(45), '45 min');
    });
  });

  group('planFastingNotifications', () {
    final cases = <({
      String name,
      bool flagOn,
      FastingSchedule? schedule,
      FastSpan? openFast,
      FastingNotificationPlan expected,
    })>[
      (
        name: 'flag off: both cancelled, even with a fast and a schedule',
        flagOn: false,
        schedule: timedSchedule,
        openFast: fast(startedAt: now.subtract(const Duration(hours: 1))),
        expected: FastingNotificationPlan.none,
      ),
      (
        name: 'no schedule, no fast: both cancelled',
        flagOn: true,
        schedule: null,
        openFast: null,
        expected: FastingNotificationPlan.none,
      ),
      (
        name: 'timed schedule, no fast: start reminder only',
        flagOn: true,
        schedule: timedSchedule,
        openFast: null,
        expected: const FastingNotificationPlan(
          startReminderMinuteOfDay: 20 * 60,
        ),
      ),
      (
        name: 'fast running: goal at start + target, no start reminder',
        flagOn: true,
        schedule: timedSchedule,
        openFast: fast(startedAt: now.subtract(const Duration(hours: 1))),
        expected: FastingNotificationPlan(
          goalReachedAt: now.add(const Duration(hours: 15)),
          targetLabel: '16 h',
        ),
      ),
      (
        name: 'fast past its goal: goal kept, no start reminder',
        flagOn: true,
        schedule: timedSchedule,
        openFast: fast(startedAt: now.subtract(const Duration(hours: 17))),
        expected: const FastingNotificationPlan(keepGoalReached: true),
      ),
      (
        name: 'goal exactly now counts as passed',
        flagOn: true,
        schedule: null,
        openFast: fast(startedAt: now.subtract(const Duration(hours: 16))),
        expected: const FastingNotificationPlan(keepGoalReached: true),
      ),
      (
        name: 'fast without a schedule still gets its goal alert',
        flagOn: true,
        schedule: null,
        openFast: fast(
          startedAt: now.subtract(const Duration(hours: 2)),
          targetMinutes: 18 * 60 + 30,
        ),
        expected: FastingNotificationPlan(
          goalReachedAt: now.add(const Duration(hours: 16, minutes: 30)),
          targetLabel: '18 h 30 min',
        ),
      ),
      (
        name: 'reminders off: no start reminder',
        flagOn: true,
        schedule: const FastingSchedule(
          protocol: FastingProtocol.sixteenEight,
          startMinuteOfDay: 20 * 60,
          remindersEnabled: false,
        ),
        openFast: null,
        expected: FastingNotificationPlan.none,
      ),
      (
        name: 'fast days only (no timed protocol): no start reminder',
        flagOn: true,
        schedule: const FastingSchedule(
          startMinuteOfDay: 20 * 60,
          fastDaysMask: 0x09,
        ),
        openFast: null,
        expected: FastingNotificationPlan.none,
      ),
      (
        name: 'timed protocol without a start time: no start reminder',
        flagOn: true,
        schedule: const FastingSchedule(
          protocol: FastingProtocol.sixteenEight,
        ),
        openFast: null,
        expected: FastingNotificationPlan.none,
      ),
    ];

    for (final c in cases) {
      test(c.name, () {
        expect(
          planFastingNotifications(
            flagOn: c.flagOn,
            schedule: c.schedule,
            openFast: c.openFast,
            now: now,
          ),
          c.expected,
        );
      });
    }
  });

  group('syncFastingNotifications on the platform', () {
    // Real "now": the service refuses to schedule in the past.
    final realNow = DateTime.now();

    test('a running fast schedules 3002 at start + target with its text, '
        'and cancels 3003', () async {
      final startedAt = realNow.subtract(const Duration(hours: 2));
      await syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: fast(startedAt: startedAt),
        now: realNow,
      );

      final goal = _notifications.scheduled[_goal]!;
      expect(
        goal.at.toUtc(),
        startedAt.add(const Duration(hours: 16)).toUtc(),
      );
      expect(goal.title, 'Fast goal reached');
      expect(goal.body, "16 h fast done. End it whenever you're ready.");
      expect(goal.details?.channelId, 'fasting_reminders');
      expect(goal.match, isNull);
      expect(_notifications.scheduled.containsKey(_start), isFalse);
      expect(_notifications.cancelled, contains(_start));
    });

    test('no fast schedules 3003 daily at the start time and cancels 3002',
        () async {
      await syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: null,
        now: realNow,
      );

      final start = _notifications.scheduled[_start]!;
      expect(start.match, DateTimeComponents.time);
      expect(start.at.hour, 20);
      expect(start.at.minute, 0);
      expect(start.at.isAfter(tz.TZDateTime.now(tz.local)), isTrue);
      expect(start.details?.channelId, 'fasting_reminders');
      expect(_notifications.scheduled.containsKey(_goal), isFalse);
      expect(_notifications.cancelled, contains(_goal));
    });

    test('flag off cancels both and schedules nothing', () async {
      // Something scheduled earlier, while the flag was on.
      await syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: null,
        now: realNow,
      );
      await syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: fast(startedAt: realNow),
        now: realNow,
      );
      expect(_notifications.scheduled.keys, contains(_goal));
      _notifications.scheduleCalls.clear();

      await syncFastingNotifications(
        flagOn: false,
        schedule: timedSchedule,
        openFast: fast(startedAt: realNow),
        now: realNow,
      );

      expect(_notifications.scheduled, isEmpty);
      expect(_notifications.scheduleCalls, isEmpty);
      expect(_notifications.cancelled, containsAll([_goal, _start]));
    });

    test('a fast past its goal cancels a pending 3002', () async {
      await syncFastingNotifications(
        flagOn: true,
        schedule: null,
        openFast: fast(startedAt: realNow),
        now: realNow,
      );
      expect(_notifications.scheduled.keys, contains(_goal));

      // Edited to have started 20 h ago.
      await syncFastingNotifications(
        flagOn: true,
        schedule: null,
        openFast: fast(
          startedAt: realNow.subtract(const Duration(hours: 20)),
        ),
        now: realNow,
      );
      expect(_notifications.scheduled.containsKey(_goal), isFalse);
    });

    test('a fast past its goal leaves a delivered 3002 in the tray', () async {
      // Nothing pending: the alert already fired and sits in the tray.
      await syncFastingNotifications(
        flagOn: true,
        schedule: null,
        openFast: fast(
          startedAt: realNow.subtract(const Duration(hours: 17)),
        ),
        now: realNow,
      );
      expect(_notifications.cancelled, isNot(contains(_goal)));
    });

    test('syncs apply in order even when called without awaiting', () async {
      final a = syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: fast(startedAt: realNow),
        now: realNow,
      );
      final b = syncFastingNotifications(
        flagOn: false,
        schedule: null,
        openFast: null,
        now: realNow,
      );
      await Future.wait([a, b]);
      expect(_notifications.scheduled, isEmpty);
    });

    test('a platform failure is swallowed', () async {
      _notifications.failNext = true;
      final plan = await syncFastingNotifications(
        flagOn: true,
        schedule: timedSchedule,
        openFast: null,
        now: realNow,
      );
      expect(plan.startReminderMinuteOfDay, 20 * 60);
    });
  });

  group('fastingNotificationsProvider', () {
    Future<(AppDatabase, ProviderContainer)> setUpApp({
      required bool flagOn,
    }) async {
      SharedPreferences.setMockInitialValues({
        AppFeature.fasting.prefsKey: flagOn,
      });
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await container.read(featureFlagsProvider.notifier).ready;
      container.listen(fastingNotificationsProvider, (_, _) {});
      return (db, container);
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('follows the schedule and the fast as they change', () async {
      final (db, _) = await setUpApp(flagOn: true);
      await settle();
      expect(_notifications.scheduled, isEmpty);

      // Schedule saved: daily start reminder.
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
      );
      await settle();
      expect(_notifications.scheduled.keys, [_start]);

      // Fast started: goal alert, no start reminder.
      // Whole seconds: Drift stores DateTime at second precision.
      final startedAt = DateTime.fromMillisecondsSinceEpoch(
        (DateTime.now().millisecondsSinceEpoch ~/ 1000 - 3600) * 1000,
      );
      final id = await db.fastingDao.startFast(
        startedAt: startedAt,
        targetMinutes: 18 * 60,
        protocol: '18_6',
      );
      await settle();
      expect(_notifications.scheduled.keys, [_goal]);
      expect(
        _notifications.scheduled[_goal]!.at.toUtc(),
        startedAt.add(const Duration(hours: 18)).toUtc(),
      );
      expect(
        _notifications.scheduled[_goal]!.body,
        "18 h fast done. End it whenever you're ready.",
      );

      // Fast ended: goal cancelled, start reminder back.
      await db.fastingDao.endFast(id, DateTime.now());
      await settle();
      expect(_notifications.scheduled.keys, [_start]);

      // Reminders turned off.
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(
          protocol: '16_8',
          startMinuteOfDay: 1200,
          remindersEnabled: false,
        ),
      );
      await settle();
      expect(_notifications.scheduled, isEmpty);
    });

    test('turning the flag off cancels both; on brings them back', () async {
      final (db, container) = await setUpApp(flagOn: true);
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
      );
      await settle();
      expect(_notifications.scheduled.keys, [_start]);

      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, false);
      await settle();
      expect(_notifications.scheduled, isEmpty);
      expect(_notifications.cancelled, containsAll([_goal, _start]));

      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, true);
      await settle();
      expect(_notifications.scheduled.keys, [_start]);
    });

    test('flag off: a schedule and a running fast schedule nothing',
        () async {
      final (db, _) = await setUpApp(flagOn: false);
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
      );
      await db.fastingDao.startFast(
        startedAt: DateTime.now(),
        targetMinutes: 16 * 60,
        protocol: '16_8',
      );
      await settle();
      expect(_notifications.scheduleCalls, isEmpty);
      expect(_notifications.cancelled, containsAll([_goal, _start]));
    });
  });
}

typedef _Scheduled = ({
  String? title,
  String? body,
  tz.TZDateTime at,
  AndroidNotificationDetails? details,
  DateTimeComponents? match,
});

/// Stands in for the Android plugin: keeps what is scheduled, and talks to
/// no platform channel.
class _RecordingNotifications extends AndroidFlutterLocalNotificationsPlugin {
  /// What is pending, by ID.
  final Map<int, _Scheduled> scheduled = {};

  /// Every zonedSchedule call's ID, in order.
  final List<int> scheduleCalls = [];

  /// Every cancelled ID.
  final Set<int> cancelled = {};

  /// Makes the next platform call throw.
  bool failNext = false;

  void reset() {
    scheduled.clear();
    scheduleCalls.clear();
    cancelled.clear();
    failNext = false;
  }

  void _maybeFail() {
    if (failNext) {
      failNext = false;
      throw PlatformException(code: 'boom');
    }
  }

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
  Future<bool?> canScheduleExactNotifications() async {
    _maybeFail();
    return true;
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
    _maybeFail();
    scheduleCalls.add(id);
    scheduled[id] = (
      title: title,
      body: body,
      at: scheduledDate,
      details: notificationDetails,
      match: matchDateTimeComponents,
    );
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    _maybeFail();
    return [
      for (final e in scheduled.entries)
        PendingNotificationRequest(e.key, e.value.title, e.value.body, null),
    ];
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    _maybeFail();
    cancelled.add(id);
    scheduled.remove(id);
  }
}
