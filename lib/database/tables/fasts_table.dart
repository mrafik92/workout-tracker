import 'package:drift/drift.dart';
import 'sync_columns_mixin.dart';

/// Timed fasts (schema v32, fasting spec §3.1).
///
/// A row is a span with a start, an optional end and a target length.
/// [endedAt] is null while the fast is running. **At most one open fast** at a
/// time; `FastingDao.startFast` enforces it.
class Fasts extends Table with SyncColumnsMixin {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();

  /// Target length in minutes, 60 to 4320 (72 h).
  IntColumn get targetMinutes => integer()();

  /// `16_8`, `18_6`, `20_4`, `omad`, `24h`, `36h` or `custom`. Display only:
  /// [targetMinutes] is the truth.
  TextColumn get protocol => text()();
  TextColumn get notes => text().nullable()();
}
