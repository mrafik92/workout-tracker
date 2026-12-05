import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/daos/fasting_mappers.dart';
import '../database/daos/user_profile_dao.dart';
import '../models/fasting.dart';
import '../services/feature_flags.dart';
import '../utils/fasting_calculations.dart';
import 'database_provider.dart';

/// Fasting data (schema v32, fasting spec §3): the DAOs' Drift rows, the
/// same data as the engine's plain models (`lib/models/fasting.dart`), and
/// the live [fastingNowProvider].
///
/// The row and model providers are data only. [fastingNowProvider] is the
/// one place the feature flag (spec §8) is checked here: with the flag off
/// it reports [FastingOff], so a screen that reads it shows nothing.

/// The running fast, or null.
final openFastProvider = StreamProvider<Fast?>((ref) {
  return ref.watch(databaseProvider).fastingDao.watchOpenFast();
});

/// Every timed fast, newest start first.
final fastsProvider = StreamProvider<List<Fast>>((ref) {
  return ref.watch(databaseProvider).fastingDao.watchFasts();
});

/// Every logged fast day, oldest first.
final fastingDaysProvider = StreamProvider<List<FastingDay>>((ref) {
  return ref.watch(databaseProvider).fastingDao.watchFastingDays();
});

/// Logged fast days with `from <= day < to` (local midnights), oldest first.
final fastingDaysInRangeProvider =
    StreamProvider.family<List<FastingDay>, ({DateTime from, DateTime to})>((
      ref,
      range,
    ) {
      return ref
          .watch(databaseProvider)
          .fastingDao
          .watchFastingDays(from: range.from, to: range.to);
    });

/// The profile's fasting schedule columns, or null when no schedule is set
/// (fasting off).
final fastingScheduleProvider = StreamProvider<FastingScheduleColumns?>((ref) {
  return ref.watch(databaseProvider).userProfileDao.watchFastingSchedule();
});

// ── Plain models for the engine ───────────────────────────────────────────

/// Every timed fast as a [FastSpan], newest start first.
final fastSpansProvider = StreamProvider<List<FastSpan>>((ref) {
  return ref
      .watch(databaseProvider)
      .fastingDao
      .watchFasts()
      .map((rows) => [for (final r in rows) r.toModel()]);
});

/// Every logged fast day as a [FastDayLog], oldest first.
final fastDayLogsProvider = StreamProvider<List<FastDayLog>>((ref) {
  return ref
      .watch(databaseProvider)
      .fastingDao
      .watchFastingDays()
      .map((rows) => [for (final r in rows) r.toModel()]);
});

/// The schedule as a [FastingSchedule], or null when none is set.
final fastingScheduleModelProvider = Provider<FastingSchedule?>((ref) {
  return ref.watch(fastingScheduleProvider).valueOrNull?.toModel();
});

// ── Live state ────────────────────────────────────────────────────────────

/// Ticks now and then on every minute boundary. Only listened to while
/// something shows a live fasting state.
///
/// Watch it for the tick, but read the time with [watchFastingNow]: the
/// value it emits goes stale within the minute, and a fast started after
/// the last tick would read as not started yet.
final fastingClockProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  yield DateTime.now();
  while (true) {
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    await Future<void>.delayed(next.difference(now));
    yield DateTime.now();
  }
});

/// What fasting looks like right now (spec §4 `currentState`), refreshed
/// once a minute. [FastingOff] while the flag is off or data is loading.
final fastingNowProvider = Provider.autoDispose<FastingNow>((ref) {
  if (!ref.watch(featureEnabledProvider(AppFeature.fasting))) {
    return const FastingOff();
  }
  final spans = ref.watch(fastSpansProvider).valueOrNull;
  final days = ref.watch(fastDayLogsProvider).valueOrNull;
  if (spans == null || days == null) return const FastingOff();
  final now = watchFastingNow(ref);
  return FastingCalculations.currentState(
    ref.watch(fastingScheduleModelProvider),
    spans,
    days,
    now,
  );
});

/// Where live fasting state reads the time. Tests pin it; the app reads
/// the real clock.
final fastingTimeSourceProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The current time for live fasting state: rebuilds on every minute tick
/// of [fastingClockProvider], and reads the time afresh whenever anything
/// else (a fast just started) rebuilds the caller.
DateTime watchFastingNow(Ref ref) {
  ref.watch(fastingClockProvider);
  return ref.watch(fastingTimeSourceProvider)();
}

/// [watchFastingNow] for widgets.
DateTime watchFastingNowIn(WidgetRef ref) {
  ref.watch(fastingClockProvider);
  return ref.watch(fastingTimeSourceProvider)();
}
