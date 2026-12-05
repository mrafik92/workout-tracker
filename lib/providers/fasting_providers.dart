import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/daos/user_profile_dao.dart';
import 'database_provider.dart';

/// Fasting data (schema v32, fasting spec §3), straight from the DAOs as
/// Drift rows. The plain models of `lib/models/fasting.dart` and the
/// once-a-minute `fastingNowProvider` are wired in a follow-up.
///
/// These are data providers only: the feature flag (spec §8) gates the
/// screens and calculations that read them, not the data.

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
