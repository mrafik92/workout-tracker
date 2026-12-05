import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/daos/fasting_mappers.dart';
import '../models/fasting.dart';
import '../services/feature_flags.dart';
import '../services/notification_service.dart';
import 'fasting_providers.dart';

/// The fasting notifications (spec §7) follow the data: whenever the flag,
/// the schedule or the running fast changes, [fastingNotificationsProvider]
/// re-plans both and applies the plan. Startup runs one
/// [syncFastingNotifications] straight from the DB and then keeps the
/// provider listened to for the app's life (`runAppStartup` in `main.dart`).
///
/// - 3002, fast goal reached: at `startedAt + target` of the running fast,
///   while that is still in the future. Once the goal has passed and the fast
///   is still running, a delivered alert is left in the tray and only a
///   still-pending one is cancelled. Cancelled when no fast is running.
/// - 3003, fast starts: daily at the schedule's start time when reminders
///   are on, a timed protocol is set and no fast is running; cancelled
///   otherwise.
/// - Flag off: both cancelled.

/// What the fasting notifications should be: null fields are cancelled.
@immutable
class FastingNotificationPlan {
  /// When the goal-reached alert fires, or null to cancel it.
  final DateTime? goalReachedAt;

  /// The running fast's target ("16 h") for the alert's text.
  final String? targetLabel;

  /// True when the running fast is past its goal: leave 3002 as it is
  /// (fired, possibly still in the tray) rather than cancel it.
  final bool keepGoalReached;

  /// The daily start reminder's minute of day, or null to cancel it.
  final int? startReminderMinuteOfDay;

  const FastingNotificationPlan({
    this.goalReachedAt,
    this.targetLabel,
    this.keepGoalReached = false,
    this.startReminderMinuteOfDay,
  });

  /// Both cancelled.
  static const none = FastingNotificationPlan();

  @override
  bool operator ==(Object other) =>
      other is FastingNotificationPlan &&
      other.goalReachedAt == goalReachedAt &&
      other.targetLabel == targetLabel &&
      other.keepGoalReached == keepGoalReached &&
      other.startReminderMinuteOfDay == startReminderMinuteOfDay;

  @override
  int get hashCode => Object.hash(
    goalReachedAt,
    targetLabel,
    keepGoalReached,
    startReminderMinuteOfDay,
  );

  @override
  String toString() =>
      'FastingNotificationPlan(goalReachedAt: $goalReachedAt, '
      'targetLabel: $targetLabel, '
      'keepGoalReached: $keepGoalReached, '
      'startReminderMinuteOfDay: $startReminderMinuteOfDay)';
}

/// A fast's target as the notification shows it: "16 h", "16 h 30 min",
/// "45 min".
String fastTargetLabel(int targetMinutes) {
  final h = targetMinutes ~/ 60;
  final m = targetMinutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

/// Decides both fasting notifications from the data. Pure.
FastingNotificationPlan planFastingNotifications({
  required bool flagOn,
  required FastingSchedule? schedule,
  required FastSpan? openFast,
  required DateTime now,
}) {
  if (!flagOn) return FastingNotificationPlan.none;

  DateTime? goalAt;
  String? label;
  var keepGoal = false;
  if (openFast != null && openFast.endedAt == null) {
    final at = openFast.startedAt.add(openFast.target);
    if (at.isAfter(now)) {
      goalAt = at;
      label = fastTargetLabel(openFast.targetMinutes);
    } else {
      keepGoal = true;
    }
  }

  final fastRunning = openFast != null && openFast.endedAt == null;
  final startMinute = schedule?.startMinuteOfDay;
  final remind =
      schedule != null &&
      schedule.remindersEnabled &&
      schedule.hasTimedFast &&
      startMinute != null &&
      !fastRunning;

  return FastingNotificationPlan(
    goalReachedAt: goalAt,
    targetLabel: label,
    keepGoalReached: keepGoal,
    startReminderMinuteOfDay: remind ? startMinute : null,
  );
}

/// Syncs are applied one after another, so a later sync's platform calls
/// never interleave with an earlier one's.
Future<void> _syncQueue = Future.value();

/// A sync that takes longer than this (a hung platform channel) is given up
/// on, so it can never block the syncs queued after it.
const _syncTimeout = Duration(seconds: 10);

/// Plans both fasting notifications ([planFastingNotifications]) and
/// schedules or cancels them to match. Never throws; completes with the
/// plan it applied.
Future<FastingNotificationPlan> syncFastingNotifications({
  required bool flagOn,
  required FastingSchedule? schedule,
  required FastSpan? openFast,
  required DateTime now,
}) {
  final plan = planFastingNotifications(
    flagOn: flagOn,
    schedule: schedule,
    openFast: openFast,
    now: now,
  );
  return applyFastingNotificationPlan(plan).then((_) => plan);
}

/// Schedules or cancels both fasting notifications to match [plan], after
/// any sync already in flight. Never throws.
Future<void> applyFastingNotificationPlan(FastingNotificationPlan plan) {
  final done = _syncQueue.then(
    (_) => _apply(plan).timeout(
      _syncTimeout,
      onTimeout: () => debugPrint('syncFastingNotifications timed out'),
    ),
  );
  _syncQueue = done;
  return done;
}

Future<void> _apply(FastingNotificationPlan plan) async {
  try {
    final goalAt = plan.goalReachedAt;
    if (plan.keepGoalReached) {
      // Past the goal with the fast still running. A delivered alert stays
      // in the tray; one still pending (the fast was edited to start
      // earlier) would fire late, so it goes.
      await NotificationService.cancelFastGoalReachedIfPending();
    } else if (goalAt == null) {
      await NotificationService.cancelFastGoalReached();
    } else {
      await NotificationService.scheduleFastGoalReached(
        at: goalAt,
        targetLabel: plan.targetLabel ?? '',
      );
    }
    final startMinute = plan.startReminderMinuteOfDay;
    if (startMinute == null) {
      await NotificationService.cancelFastStartReminder();
    } else {
      await NotificationService.scheduleFastStartReminder(
        minuteOfDay: startMinute,
      );
    }
  } catch (e) {
    debugPrint('syncFastingNotifications failed (non-fatal): $e');
  }
}

/// Keeps the fasting notifications in step with the flag, the schedule and
/// the running fast. Listen to it for the app's life; each rebuild syncs.
///
/// Its value is the plan it last applied, or null while the data it needs
/// is still loading (nothing is changed then). With the flag off it reads
/// no fasting data and cancels both.
final fastingNotificationsProvider = Provider<FastingNotificationPlan?>((ref) {
  final flagOn = ref.watch(featureEnabledProvider(AppFeature.fasting));
  if (!flagOn) {
    unawaited(applyFastingNotificationPlan(FastingNotificationPlan.none));
    return FastingNotificationPlan.none;
  }

  // The schedule's row provider, not `fastingScheduleModelProvider`, so a
  // schedule still loading is not mistaken for "no schedule".
  final scheduleAsync = ref.watch(fastingScheduleProvider);
  final openAsync = ref.watch(openFastProvider);
  if (!scheduleAsync.hasValue || !openAsync.hasValue) return null;

  final plan = planFastingNotifications(
    flagOn: true,
    schedule: scheduleAsync.valueOrNull?.toModel(),
    openFast: openAsync.valueOrNull?.toModel(),
    now: DateTime.now(),
  );
  unawaited(applyFastingNotificationPlan(plan));
  return plan;
});
