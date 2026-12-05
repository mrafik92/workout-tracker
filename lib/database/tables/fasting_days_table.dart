import 'package:drift/drift.dart';
import 'sync_columns_mixin.dart';

/// Logged fast days (schema v32, fasting spec §3.2).
///
/// A planned fast day has no row until the user logs it; rows record what
/// happened. [day] is local midnight and is unique among live rows
/// (`deleted_at IS NULL`), so `FastingDao.upsertFastingDay` replaces.
@TableIndex.sql(
  'CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_days_live_day '
  'ON fasting_days (day) WHERE deleted_at IS NULL',
)
class FastingDays extends Table with SyncColumnsMixin {
  IntColumn get id => integer().autoIncrement()();

  /// Local midnight of the day.
  DateTimeColumn get day => dateTime()();

  /// `modified`, `water` or `timeRestricted`.
  TextColumn get type => text()();

  /// 0 for `water`; ignored for `timeRestricted`.
  IntColumn get kcalTarget => integer().withDefault(const Constant(0))();

  /// `done`, `broken` (ate normally) or `skipped` (planned day not fasted).
  TextColumn get status => text().withDefault(const Constant('done'))();
  TextColumn get notes => text().nullable()();
}
