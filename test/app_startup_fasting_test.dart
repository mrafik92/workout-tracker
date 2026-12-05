import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart'
    show FlutterLocalNotificationsPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/main.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/services/notification_service.dart';

/// `runAppStartup` and the fasting notifications (fasting spec §7, §8): the
/// flag preload, the startup sync and the keep-alive listener. Startup must
/// still never hang when any of them throws or hangs.

const _goal = NotificationService.fastGoalReachedId;
const _start = NotificationService.fastStartReminderId;

final _notifications = _Notifications();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    FlutterLocalNotificationsPlatform.instance = _notifications;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _notifications.reset();
  });

  Future<(AppDatabase, ProviderContainer)> app({
    Map<String, Object> prefs = const {},
    List<Override> overrides = const [],
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db), ...overrides],
    );
    addTearDown(container.dispose);
    return (db, container);
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  final flagOn = {AppFeature.fasting.prefsKey: true};

  test('startup preloads the flags, so the first frame has the real value',
      () async {
    final (_, container) = await app(prefs: flagOn);

    final result = await runAppStartup(container);

    expect(result.success, isTrue);
    expect(container.read(featureEnabledProvider(AppFeature.fasting)), isTrue);
    await settle();
  });

  test('flag on: startup schedules the start reminder from the DB, and the '
      'kept-alive provider follows a fast started afterwards', () async {
    final (db, container) = await app(prefs: flagOn);
    await db.userProfileDao.saveFastingSchedule(
      const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
    );

    final result = await runAppStartup(container);
    await settle();

    expect(result.success, isTrue);
    expect(_notifications.scheduled.keys, contains(_start));
    expect(_notifications.scheduled.keys, isNot(contains(_goal)));

    await db.fastingDao.startFast(
      startedAt: DateTime.now(),
      targetMinutes: 16 * 60,
      protocol: '16_8',
    );
    await settle();
    expect(_notifications.scheduled.keys, contains(_goal));
    expect(_notifications.scheduled.keys, isNot(contains(_start)));
  });

  test('flag off: startup cancels 3002 and 3003 and schedules neither',
      () async {
    final (db, container) = await app();
    await db.userProfileDao.saveFastingSchedule(
      const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
    );
    await db.fastingDao.startFast(
      startedAt: DateTime.now(),
      targetMinutes: 16 * 60,
      protocol: '16_8',
    );

    final result = await runAppStartup(container);
    await settle();

    expect(result.success, isTrue);
    expect(_notifications.cancelled, containsAll([_goal, _start]));
    expect(_notifications.scheduled.keys, isNot(contains(_goal)));
    expect(_notifications.scheduled.keys, isNot(contains(_start)));
  });

  test('a flag preload that throws does not stop startup', () async {
    final (_, container) = await app(
      prefs: flagOn,
      overrides: [
        featureFlagsProvider.overrideWith(
          () => _BrokenFlags(Future.error(StateError('prefs broken'))),
        ),
      ],
    );

    final result = await runAppStartup(container);

    expect(result.success, isTrue);
    await settle();
  });

  test('a flag preload that hangs does not stop startup', () async {
    final (_, container) = await app(
      prefs: flagOn,
      overrides: [
        featureFlagsProvider.overrideWith(
          () => _BrokenFlags(Completer<void>().future),
        ),
      ],
    );

    final watch = Stopwatch()..start();
    final result = await runAppStartup(container);

    expect(result.success, isTrue);
    expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
    await settle();
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a fasting sync whose platform calls throw does not stop startup',
      () async {
    _notifications.mode = _Mode.throws;
    final (db, container) = await app(prefs: flagOn);
    await db.userProfileDao.saveFastingSchedule(
      const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
    );

    final result = await runAppStartup(container);

    expect(result.success, isTrue);
    await settle();
  });

  test('a fasting sync whose platform calls hang does not stop startup',
      () async {
    _notifications.mode = _Mode.hangs;
    final (db, container) = await app(prefs: flagOn);
    await db.userProfileDao.saveFastingSchedule(
      const FastingScheduleColumns(protocol: '16_8', startMinuteOfDay: 1200),
    );
    await db.fastingDao.startFast(
      startedAt: DateTime.now(),
      targetMinutes: 16 * 60,
      protocol: '16_8',
    );

    final watch = Stopwatch()..start();
    final result = await runAppStartup(container);

    expect(result.success, isTrue);
    // The sync is off the critical path: no waiting on its timeout.
    expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
    await settle();
  });
}

/// Flags whose `ready` throws or never completes.
class _BrokenFlags extends FeatureFlagsNotifier {
  _BrokenFlags(this._ready);

  final Future<void> _ready;

  @override
  Future<void> get ready => _ready;
}

enum _Mode { works, throws, hangs }

/// The Android plugin, recording what is scheduled. Scheduling and
/// cancelling can be made to throw or hang.
class _Notifications extends AndroidFlutterLocalNotificationsPlugin {
  final Map<int, tz.TZDateTime> scheduled = {};
  final Set<int> cancelled = {};
  _Mode mode = _Mode.works;

  void reset() {
    scheduled.clear();
    cancelled.clear();
    mode = _Mode.works;
  }

  Future<void> _gate() {
    switch (mode) {
      case _Mode.works:
        return Future.value();
      case _Mode.throws:
        return Future.error(StateError('injected platform failure'));
      case _Mode.hangs:
        return Completer<void>().future;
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
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      const [];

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
    await _gate();
    scheduled[id] = scheduledDate;
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    await _gate();
    cancelled.add(id);
    scheduled.remove(id);
  }
}
