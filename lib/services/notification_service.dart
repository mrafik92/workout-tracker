import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../database/app_database.dart';
import '../utils/task_timing.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const _androidSmallIcon = 'ic_stat_notify';

  // Supplement & Flash Workout reminders channel (v2 ensures sound/vibration
  // and heads-up Importance.max on upgraded installs — Android channels are
  // immutable once created).
  static const _channelId = 'supplement_and_workout_reminders';
  static const _channelName = 'Reminders';
  static const _channelDesc =
      'Scheduled reminders for your supplements and flash workouts';

  static const _androidDetails = AndroidNotificationDetails(
    _channelId,
    _channelName,
    channelDescription: _channelDesc,
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.reminder,
    icon: _androidSmallIcon,
  );

  // Live workout status notification (ongoing low-priority progress bar)
  static const _workoutChannelId = 'workout_session';
  static const _workoutChannelName = 'Active Workout';
  static const _workoutNotifId = 2001;

  // Rest timer completion alert channel (high-priority heads-up notification so
  // both the phone and connected smartwatches buzz & pop up when rest ends,
  // matching supplement reminder delivery).
  static const _restAlertChannelId = 'rest_timer_alerts';
  static const _restAlertChannelName = 'Rest Timer';
  static const _restAlertChannelDesc =
      'Heads-up alert when your rest between sets finishes';
  static const restAlertNotifId = 2002;

  static const _restAlertAndroidDetails = AndroidNotificationDetails(
    _restAlertChannelId,
    _restAlertChannelName,
    channelDescription: _restAlertChannelDesc,
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    autoCancel: true,
    ongoing: false,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.alarm,
    icon: _androidSmallIcon,
  );

  // Weigh-in reminders channel
  static const _weighInChannelId = 'weigh_in_reminders_v2';
  static const _weighInChannelName = 'Weigh-in Reminders';
  static const _weighInChannelDesc =
      'Reminders to log a new body weight for your weight goal plan';
  static const weighInReminderId = 3001;

  static const _weighInAndroidDetails = AndroidNotificationDetails(
    _weighInChannelId,
    _weighInChannelName,
    channelDescription: _weighInChannelDesc,
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.reminder,
    icon: _androidSmallIcon,
  );

  // Fasting channel (fasting spec §7): the goal-reached alert and the daily
  // "fast starts" reminder. Same delivery as weigh-in reminders.
  static const _fastingChannelId = 'fasting_reminders';
  static const _fastingChannelName = 'Fasting';
  static const _fastingChannelDesc =
      'When a fast reaches its goal, and when your usual fast starts';
  static const fastGoalReachedId = 3002;
  static const fastStartReminderId = 3003;

  static const _fastingAndroidDetails = AndroidNotificationDetails(
    _fastingChannelId,
    _fastingChannelName,
    channelDescription: _fastingChannelDesc,
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.reminder,
    icon: _androidSmallIcon,
  );

  static const _darwinDetails = DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
    presentBanner: true,
    presentList: true,
  );

  static const _restDarwinDetails = DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: false,
    presentSound: true,
    presentBanner: true,
    presentList: true,
    interruptionLevel: InterruptionLevel.timeSensitive,
  );

  static const _defaultDetails = NotificationDetails(
    android: _androidDetails,
    iOS: _darwinDetails,
    macOS: _darwinDetails,
  );

  static const _fastingDetails = NotificationDetails(
    android: _fastingAndroidDetails,
    iOS: _darwinDetails,
    macOS: _darwinDetails,
  );

  static const _restAlertDetails = NotificationDetails(
    android: _restAlertAndroidDetails,
    iOS: _restDarwinDetails,
    macOS: _restDarwinDetails,
  );

  static Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));

    const android = AndroidInitializationSettings(_androidSmallIcon);
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      ),
    );
    _initialized = true;

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDesc,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _restAlertChannelId,
          _restAlertChannelName,
          description: _restAlertChannelDesc,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _weighInChannelId,
          _weighInChannelName,
          description: _weighInChannelDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _fastingChannelId,
          _fastingChannelName,
          description: _fastingChannelDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _workoutChannelId,
          _workoutChannelName,
          description: 'Live workout progress',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
        ),
      );
      await androidImpl.requestNotificationsPermission();
    }
  }

  /// Ensures OS-level notification (and, if needed, exact-alarm) permissions
  /// are requested when the user actively enables or saves a reminder.
  static Future<bool> ensurePermissions({bool requestExactIfNeeded = true}) async {
    try {
      if (!_initialized) {
        await init();
      }
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        var enabled = await androidImpl.areNotificationsEnabled();
        if (enabled == false) {
          enabled = await androidImpl.requestNotificationsPermission();
        }
        if (requestExactIfNeeded) {
          final canExact =
              await androidImpl.canScheduleExactNotifications() ?? false;
          if (!canExact) {
            await androidImpl.requestExactAlarmsPermission();
          }
        }
        return enabled ?? true;
      }

      final iosImpl = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final granted = await iosImpl.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } catch (e) {
      debugPrint('NotificationService.ensurePermissions failed: $e');
      return true;
    }
  }

  /// Resolves the best-matching IANA [tz.Location] for [sample] using both UTC
  /// offset and timezone abbreviation.
  @visibleForTesting
  static tz.Location resolveLocalLocationFor(DateTime sample) {
    final offsetMs = sample.timeZoneOffset.inMilliseconds;
    final sampleMs = sample.millisecondsSinceEpoch;
    final tzName = sample.timeZoneName;

    final direct = tz.timeZoneDatabase.locations[tzName];
    if (direct != null) return direct;

    const preferredPrefixes = [
      'Europe/',
      'America/',
      'Asia/',
      'Australia/',
      'Pacific/',
      'Africa/',
    ];

    tz.Location? preferredAbbrevMatch;
    tz.Location? anyAbbrevMatch;
    tz.Location? offsetFallback;

    for (final loc in tz.timeZoneDatabase.locations.values) {
      final zone = loc.timeZone(sampleMs);
      if (zone.offset != offsetMs) continue;
      offsetFallback ??= loc;

      if (zone.abbreviation == tzName || loc.name.contains(tzName)) {
        anyAbbrevMatch ??= loc;
        if (preferredAbbrevMatch == null &&
            preferredPrefixes.any((p) => loc.name.startsWith(p))) {
          preferredAbbrevMatch = loc;
          break;
        }
      }
    }

    return preferredAbbrevMatch ?? anyAbbrevMatch ?? offsetFallback ?? tz.UTC;
  }

  static Future<AndroidScheduleMode> _resolveAndroidScheduleMode() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
    final canExact = await androidImpl.canScheduleExactNotifications() ?? false;
    return canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  /// Returns null on success, or an error string on failure.
  static Future<String?> scheduleDailyReminder({
    required int id,
    required String title,
    required int hour,
    required int minute,
    String body = 'Daily reminder',
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final scheduled = _nextInstanceOfTime(hour, minute);
      final mode = await _resolveAndroidScheduleMode();
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        _defaultDetails,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return null; // success
    } catch (e) {
      debugPrint('NotificationService.scheduleDailyReminder($id) failed: $e');
      return e.toString();
    }
  }

  static Future<void> cancelReminder(int id) async {
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('NotificationService.cancelReminder failed: $e');
    }
  }

  // ── Reminder notification IDs (#40) ───────────────────────────────────────
  //
  // Each recurring reminder owns a block of 8 IDs: `base + 0` for a daily
  // reminder and `base + weekday` (1 = Mon … 7 = Sun) for chosen weekdays.
  // Each kind has its own range, so no two reminders (or kinds) share an ID,
  // and every range sits above the fixed IDs (2001, 2002, 3001, 3002, 3003):
  //
  //   supplements     1,000,000 + taskId * 8 + slot
  //   flash workouts  100,000,000 + wodId * 8 + slot
  //
  // Before #40, supplements used `taskId` / `taskId * 10 + weekday` and flash
  // workouts `10000 + wodId` / `(10000 + wodId) * 10 + weekday`, which
  // overlapped each other and the fixed IDs. [sweepLegacyReminderIds] clears
  // those once.
  static const _slotsPerReminder = 8;
  static const _supplementRangeStart = 1000000;
  static const _flashRangeStart = 100000000;

  /// First notification ID of a supplement (daily task) reminder's block.
  static int supplementReminderId(int taskId) =>
      _supplementRangeStart + taskId * _slotsPerReminder;

  /// First notification ID of a flash workout reminder's block.
  static int flashWorkoutReminderId(int wodId) =>
      _flashRangeStart + wodId * _slotsPerReminder;

  /// The fixed, non-recurring notification IDs.
  static const fixedNotificationIds = {
    _workoutNotifId,
    restAlertNotifId,
    weighInReminderId,
    fastGoalReachedId,
    fastStartReminderId,
  };

  /// The notification IDs a reminder block starting at [baseId] uses for
  /// [daysMask] (null, 0 or all days = one daily notification).
  static Set<int> notificationIdsFor(int baseId, int? daysMask) {
    final mask = (daysMask == null || daysMask == 0) ? 0x7F : (daysMask & 0x7F);
    if (mask == 0x7F) return {baseId};
    return {
      for (int i = 0; i < 7; i++)
        if ((mask & (1 << i)) != 0) baseId + (i + 1),
    };
  }

  /// The IDs the pre-#40 scheme could have used for these tasks and flash
  /// workouts, minus the fixed IDs (those still mean what they meant).
  static Set<int> legacyReminderIds({
    required int maxHistoricalTaskId,
    required Iterable<int> flashWodIds,
  }) {
    Iterable<int> block(int base) sync* {
      yield base;
      for (int weekday = 1; weekday <= 7; weekday++) {
        yield base * 10 + weekday;
      }
    }

    return {
      for (int taskId = 1; taskId <= maxHistoricalTaskId; taskId++)
        ...block(taskId),
      for (final wodId in flashWodIds) ...block(10000 + wodId),
    }..removeAll(fixedNotificationIds);
  }

  /// Formats a weekday bitmask (bit 0 = Mon … bit 6 = Sun) + time as a human label.
  static String formatReminderSchedule(int? daysMask, int hour, int minute) {
    final timeStr =
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    final mask = (daysMask == null || daysMask == 0) ? 0x7F : (daysMask & 0x7F);
    if (mask == 0x7F) return 'Daily at $timeStr';
    if (mask == 0x1F) return 'Weekdays at $timeStr';
    if (mask == 0x60) return 'Weekends at $timeStr';
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final parts = <String>[];
    for (int i = 0; i < 7; i++) {
      if ((mask & (1 << i)) != 0) parts.add(names[i]);
    }
    return '${parts.join(', ')} at $timeStr';
  }

  /// Builds a concise subtitle for a supplement reminder notification.
  static String formatSupplementReminderBody({String? dose, String? timing}) {
    final parts = <String>[
      if (dose != null && dose.trim().isNotEmpty) dose.trim(),
      // The app's label ("Pre-workout"), not the stored value (#26).
      if (timing != null && timing.trim().isNotEmpty) taskTimingLabel(timing),
    ];
    return parts.isEmpty ? 'Time to take your supplement' : parts.join(' · ');
  }

  /// Schedules a daily or selected-weekdays reminder in the block that
  /// starts at [baseId] (see [supplementReminderId] / [flashWorkoutReminderId]).
  static Future<String?> scheduleRecurringReminder({
    required int baseId,
    required String title,
    required int hour,
    required int minute,
    int? daysMask,
    String? body,
  }) async {
    await cancelRecurringReminder(baseId);
    final mask = (daysMask == null || daysMask == 0) ? 0x7F : (daysMask & 0x7F);
    if (mask == 0x7F) {
      return scheduleDailyReminder(
        id: baseId,
        title: title,
        hour: hour,
        minute: minute,
        body: body ?? 'Daily reminder',
      );
    }
    try {
      if (!_initialized) {
        await init();
      }
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final mode = await _resolveAndroidScheduleMode();
      for (int i = 0; i < 7; i++) {
        if ((mask & (1 << i)) == 0) continue;
        final weekday = i + 1; // 1 = Monday … 7 = Sunday
        final scheduled = _nextInstanceOfWeekdayAndTime(weekday, hour, minute);
        await _plugin.zonedSchedule(
          baseId + weekday,
          title,
          body ?? 'Scheduled reminder',
          scheduled,
          _defaultDetails,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          androidScheduleMode: mode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
      return null;
    } catch (e) {
      debugPrint(
        'NotificationService.scheduleRecurringReminder($baseId) failed: $e',
      );
      return e.toString();
    }
  }

  /// Deregisters the whole block at [baseId]: the daily alarm (`baseId`) and
  /// all 7 weekday alarms (`baseId + 1..7`), so deleting or pausing a
  /// supplement/WOD leaves zero orphaned OS timers behind.
  static Future<void> cancelRecurringReminder(int baseId) async {
    try {
      if (!_initialized) {
        await init();
      }
      for (int slot = 0; slot < _slotsPerReminder; slot++) {
        await _plugin.cancel(baseId + slot);
      }
    } catch (e) {
      debugPrint('NotificationService.cancelRecurringReminder failed: $e');
    }
  }

  static Future<String?> scheduleSupplementReminder({
    required int taskId,
    required String title,
    required int hour,
    required int minute,
    int? daysMask,
    String? body,
  }) =>
      scheduleRecurringReminder(
        baseId: supplementReminderId(taskId),
        title: title,
        hour: hour,
        minute: minute,
        daysMask: daysMask,
        body: body,
      );

  static Future<void> cancelSupplementReminder(int taskId) =>
      cancelRecurringReminder(supplementReminderId(taskId));

  static Future<String?> scheduleFlashWorkoutReminder({
    required int wodId,
    required String title,
    required int hour,
    required int minute,
    int? daysMask,
  }) =>
      scheduleRecurringReminder(
        baseId: flashWorkoutReminderId(wodId),
        title: title,
        hour: hour,
        minute: minute,
        daysMask: daysMask,
        body: 'Flash workout reminder',
      );

  static Future<void> cancelFlashWorkoutReminder(int wodId) =>
      cancelRecurringReminder(flashWorkoutReminderId(wodId));

  /// Re-registers all active supplement and flash workout reminders stored in
  /// SQLite, AND purges any orphaned OS alarms left behind by previously
  /// deleted tasks or flash workouts.
  ///
  /// With [sweepLegacyIds], first cancels every ID the pre-#40 scheme could
  /// have used (see [legacyReminderIds]); startup does this once.
  static Future<void> rescheduleAllSavedReminders({
    required List<DailyTask> tasks,
    required List<WodTemplate> flashWorkouts,
    int maxHistoricalTaskId = 0,
    bool sweepLegacyIds = false,
  }) async {
    if (!_initialized) {
      await init();
    }

    if (sweepLegacyIds) {
      await sweepLegacyReminderIds(
        maxHistoricalTaskId: maxHistoricalTaskId,
        flashWodIds: flashWorkouts.map((w) => w.id),
      );
    }

    final validIds = <int>{...fixedNotificationIds};
    final activeTaskIds = <int>{};

    for (final task in tasks) {
      if (!task.isEnabled ||
          task.reminderHour == null ||
          task.reminderMinute == null) {
        await cancelSupplementReminder(task.id);
        continue;
      }
      activeTaskIds.add(task.id);
      validIds.addAll(
        notificationIdsFor(supplementReminderId(task.id), task.reminderDays),
      );
      await scheduleRecurringReminder(
        baseId: supplementReminderId(task.id),
        title: task.name,
        hour: task.reminderHour!,
        minute: task.reminderMinute!,
        daysMask: task.reminderDays,
        body: formatSupplementReminderBody(
          dose: task.dose,
          timing: task.timing,
        ),
      );
    }

    for (final wod in flashWorkouts) {
      if (wod.isArchived ||
          wod.reminderHour == null ||
          wod.reminderMinute == null) {
        await cancelFlashWorkoutReminder(wod.id);
        continue;
      }
      validIds.addAll(
        notificationIdsFor(flashWorkoutReminderId(wod.id), wod.reminderDays),
      );
      await scheduleFlashWorkoutReminder(
        wodId: wod.id,
        title: wod.name,
        hour: wod.reminderHour!,
        minute: wod.reminderMinute!,
        daysMask: wod.reminderDays,
      );
    }

    // 1. Cancel any orphaned alarms reported by pendingNotificationRequests().
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final req in pending) {
        if (!validIds.contains(req.id)) {
          await _plugin.cancel(req.id);
        }
      }
    } catch (e) {
      debugPrint('NotificationService: pending request prune failed: $e');
    }

    // 2. Sweep historical deleted task IDs (1 .. maxHistoricalTaskId) directly
    // in OS AlarmManager so alarms scheduled before rows were deleted in older
    // builds are guaranteed to be deregistered too.
    for (int id = 1; id <= maxHistoricalTaskId; id++) {
      if (!activeTaskIds.contains(id)) {
        await cancelSupplementReminder(id);
      }
    }
  }

  /// Cancels every ID the pre-#40 scheme could have scheduled. Safe to run
  /// before scheduling with the new IDs: the two schemes are only mixed here.
  static Future<void> sweepLegacyReminderIds({
    required int maxHistoricalTaskId,
    required Iterable<int> flashWodIds,
  }) async {
    final ids = legacyReminderIds(
      maxHistoricalTaskId: maxHistoricalTaskId,
      flashWodIds: flashWodIds,
    );
    for (final id in ids) {
      try {
        await _plugin.cancel(id);
      } catch (e) {
        debugPrint('NotificationService: legacy reminder sweep ($id) failed: $e');
      }
    }
  }

  // ── Rest Timer Alerts (Smartwatch + Lock-Screen Heads-Up) ─────────────────

  /// Schedules an exact OS alarm for [endsAt] on the high-priority Rest Timer
  /// channel so locked/backgrounded devices AND smartwatches buzz & pop up the
  /// instant rest finishes.
  static Future<void> scheduleRestTimerAlert({
    required DateTime endsAt,
    String title = 'Rest complete!',
    required String body,
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancel(restAlertNotifId);
      if (!endsAt.isAfter(DateTime.now())) return;
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final mode = await _resolveAndroidScheduleMode();
      await _plugin.zonedSchedule(
        restAlertNotifId,
        title,
        body.isEmpty ? 'Time for your next set' : body,
        tz.TZDateTime.from(endsAt, tz.local),
        _restAlertDetails,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
      );
    } catch (e) {
      debugPrint('NotificationService.scheduleRestTimerAlert failed: $e');
    }
  }

  /// Fires the high-priority rest-complete notification immediately (used when
  /// the countdown reaches 0 in the foreground, cancelling the scheduled backup
  /// alarm first so smartwatches get exactly one crisp buzz + pop-up).
  static Future<void> showRestCompleteAlert({
    String title = 'Rest complete!',
    required String body,
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancel(restAlertNotifId);
      await _plugin.show(
        restAlertNotifId,
        title,
        body.isEmpty ? 'Time for your next set' : body,
        _restAlertDetails,
      );
    } catch (e) {
      debugPrint('NotificationService.showRestCompleteAlert failed: $e');
    }
  }

  static Future<void> cancelRestTimerAlert() async {
    try {
      if (!_initialized) return;
      await _plugin.cancel(restAlertNotifId);
    } catch (e) {
      debugPrint('NotificationService.cancelRestTimerAlert failed: $e');
    }
  }

  // ── Weigh-in Reminders ────────────────────────────────────────────────────

  static Future<String?> scheduleNextWeighInReminder({
    required DateTime anchorDate,
    required int intervalDays,
    String title = 'Time for a quick weigh-in',
    String body = "Log today's weight to keep your plan accurate.",
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final due = anchorDate.add(Duration(days: intervalDays));
      final now = DateTime.now();
      final fireAt = due.isAfter(now) ? due : now.add(const Duration(hours: 1));
      final mode = await _resolveAndroidScheduleMode();

      await _plugin.zonedSchedule(
        weighInReminderId,
        title,
        body,
        tz.TZDateTime.from(fireAt, tz.local),
        const NotificationDetails(
          android: _weighInAndroidDetails,
          iOS: _darwinDetails,
          macOS: _darwinDetails,
        ),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  static Future<void> cancelWeighInReminder() async {
    try {
      await _plugin.cancel(weighInReminderId);
    } catch (e) {
      debugPrint('NotificationService.cancelWeighInReminder failed: $e');
    }
  }

  // ── Fasting (fasting spec §7) ─────────────────────────────────────────────

  /// Schedules the one-off "fast goal reached" alert (ID 3002) at [at],
  /// replacing any earlier one. [targetLabel] is the fast's target ("16 h").
  /// Does nothing but cancel when [at] is not in the future. Returns null on
  /// success, or an error string.
  static Future<String?> scheduleFastGoalReached({
    required DateTime at,
    required String targetLabel,
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      if (!at.isAfter(DateTime.now())) {
        await _plugin.cancel(fastGoalReachedId);
        return null;
      }
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final mode = await _resolveAndroidScheduleMode();
      await _plugin.zonedSchedule(
        fastGoalReachedId,
        'Fast goal reached',
        fastGoalReachedBody(targetLabel),
        tz.TZDateTime.from(at, tz.local),
        _fastingDetails,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
      );
      return null;
    } catch (e) {
      debugPrint('NotificationService.scheduleFastGoalReached failed: $e');
      return e.toString();
    }
  }

  /// The goal-reached alert's text: "16 h fast done. End it whenever you're
  /// ready."
  static String fastGoalReachedBody(String targetLabel) =>
      "$targetLabel fast done. End it whenever you're ready.";

  static Future<void> cancelFastGoalReached() async {
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancel(fastGoalReachedId);
    } catch (e) {
      debugPrint('NotificationService.cancelFastGoalReached failed: $e');
    }
  }

  /// Cancels the goal-reached alert (ID 3002) only while it is still
  /// pending. Once it has fired it is left alone, so cancelling never sweeps
  /// a delivered alert out of the tray.
  static Future<void> cancelFastGoalReachedIfPending() async {
    try {
      if (!_initialized) {
        await init();
      }
      final pending = await _plugin.pendingNotificationRequests();
      if (pending.any((r) => r.id == fastGoalReachedId)) {
        await _plugin.cancel(fastGoalReachedId);
      }
    } catch (e) {
      debugPrint(
        'NotificationService.cancelFastGoalReachedIfPending failed: $e',
      );
    }
  }

  /// Schedules the daily "fast starts" reminder (ID 3003) at [minuteOfDay]
  /// minutes after local midnight, replacing any earlier one. Returns null
  /// on success, or an error string.
  static Future<String?> scheduleFastStartReminder({
    required int minuteOfDay,
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      final minute = minuteOfDay.clamp(0, 24 * 60 - 1);
      tz.setLocalLocation(resolveLocalLocationFor(DateTime.now()));
      final mode = await _resolveAndroidScheduleMode();
      await _plugin.zonedSchedule(
        fastStartReminderId,
        'Time to start your fast',
        'Start the timer when you finish your last meal.',
        _nextInstanceOfTime(minute ~/ 60, minute % 60),
        _fastingDetails,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return null;
    } catch (e) {
      debugPrint('NotificationService.scheduleFastStartReminder failed: $e');
      return e.toString();
    }
  }

  static Future<void> cancelFastStartReminder() async {
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancel(fastStartReminderId);
    } catch (e) {
      debugPrint('NotificationService.cancelFastStartReminder failed: $e');
    }
  }

  /// Shows (or updates) a persistent workout-status notification.
  static Future<void> showWorkoutStatus({
    required String title,
    required String body,
    int? chronoMs,
    bool chronoCountDown = false,
  }) async {
    if (!_initialized) return;
    await _plugin.show(
      _workoutNotifId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _workoutChannelId,
          _workoutChannelName,
          channelDescription: 'Live workout progress',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          playSound: false,
          enableVibration: false,
          icon: _androidSmallIcon,
          when: chronoMs,
          usesChronometer: chronoMs != null,
          chronometerCountDown: chronoCountDown,
          showWhen: chronoMs != null,
        ),
      ),
    );
  }

  static Future<void> cancelWorkoutStatus() async {
    try {
      if (!_initialized) return;
      await _plugin.cancel(_workoutNotifId);
    } catch (e) {
      debugPrint('NotificationService.cancelWorkoutStatus failed: $e');
    }
  }

  static tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static tz.TZDateTime _nextInstanceOfWeekdayAndTime(
      int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
