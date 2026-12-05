import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/fasting_days_table.dart';
import '../tables/fasts_table.dart';

part 'fasting_dao.g.dart';

/// Thrown by [FastingDao.startFast] (and [FastingDao.updateFast] when it
/// would reopen a fast) while another fast is still running: at most one
/// fast is open at a time (fasting spec §3.1).
class FastAlreadyRunningException implements Exception {
  const FastAlreadyRunningException(this.openFastId);

  /// The id of the fast that is already running.
  final int openFastId;

  @override
  String toString() =>
      'FastAlreadyRunningException: fast $openFastId is still running';
}

/// Timed fasts and logged fast days (schema v32, fasting spec §3).
///
/// Every read skips soft-deleted rows (`deletedAt != null`, written only by
/// a future sync). Deletes are hard deletes; the v29 sync triggers record
/// their tombstones.
@DriftAccessor(tables: [Fasts, FastingDays])
class FastingDao extends DatabaseAccessor<AppDatabase> with _$FastingDaoMixin {
  FastingDao(super.db);

  /// Shortest and longest allowed target, in minutes (1 h to 72 h).
  static const int minTargetMinutes = 60;
  static const int maxTargetMinutes = 4320;

  // ── Timed fasts ─────────────────────────────────────────────────────────

  /// Every live fast, newest start first. With [since], only fasts that
  /// started at or after it.
  Stream<List<Fast>> watchFasts({DateTime? since}) =>
      _fastsQuery(since).watch();

  Future<List<Fast>> getFasts({DateTime? since}) => _fastsQuery(since).get();

  SimpleSelectStatement<$FastsTable, Fast> _fastsQuery(DateTime? since) {
    final q = select(fasts)..where((f) => f.deletedAt.isNull());
    if (since != null) {
      q.where((f) => f.startedAt.isBiggerOrEqualValue(since));
    }
    return q..orderBy([
      (f) => OrderingTerm(expression: f.startedAt, mode: OrderingMode.desc),
      (f) => OrderingTerm(expression: f.id, mode: OrderingMode.desc),
    ]);
  }

  /// The running fast, or null.
  Stream<Fast?> watchOpenFast() => _openFastQuery().watchSingleOrNull();

  Future<Fast?> getOpenFast() => _openFastQuery().getSingleOrNull();

  SimpleSelectStatement<$FastsTable, Fast> _openFastQuery() => select(fasts)
    ..where((f) => f.endedAt.isNull() & f.deletedAt.isNull())
    ..orderBy([
      (f) => OrderingTerm(expression: f.startedAt, mode: OrderingMode.desc),
    ])
    ..limit(1);

  Future<Fast?> getFast(int id) =>
      (select(fasts)..where((f) => f.id.equals(id))).getSingleOrNull();

  /// Starts a fast and returns its id.
  ///
  /// Throws [FastAlreadyRunningException] while another fast is open, and
  /// [RangeError] when [targetMinutes] is outside 60 to 4320.
  Future<int> startFast({
    required DateTime startedAt,
    required int targetMinutes,
    required String protocol,
    String? notes,
  }) {
    _checkTarget(targetMinutes);
    return transaction(() async {
      final open = await getOpenFast();
      if (open != null) throw FastAlreadyRunningException(open.id);
      return into(fasts).insert(
        FastsCompanion.insert(
          startedAt: startedAt,
          targetMinutes: targetMinutes,
          protocol: protocol,
          notes: Value(notes),
        ),
      );
    });
  }

  /// Ends fast [id] at [endedAt]. Returns whether a row was updated.
  Future<bool> endFast(int id, DateTime endedAt) async {
    final n = await (update(fasts)..where((f) => f.id.equals(id))).write(
      FastsCompanion(endedAt: Value(endedAt)),
    );
    return n > 0;
  }

  /// Applies [changes] to fast [id] (edited times, target, protocol, notes).
  /// Returns whether a row was updated.
  ///
  /// Throws [FastAlreadyRunningException] when it would reopen fast [id]
  /// (`endedAt` set to null) while another fast is open, and [RangeError]
  /// for an out-of-range target.
  Future<bool> updateFast(int id, FastsCompanion changes) {
    if (changes.targetMinutes.present) {
      _checkTarget(changes.targetMinutes.value);
    }
    return transaction(() async {
      if (changes.endedAt.present && changes.endedAt.value == null) {
        final open = await getOpenFast();
        if (open != null && open.id != id) {
          throw FastAlreadyRunningException(open.id);
        }
      }
      final n = await (update(fasts)..where((f) => f.id.equals(id))).write(
        changes.copyWith(id: const Value.absent()),
      );
      return n > 0;
    });
  }

  Future<int> deleteFast(int id) =>
      (delete(fasts)..where((f) => f.id.equals(id))).go();

  void _checkTarget(int minutes) => RangeError.checkValueInInterval(
    minutes,
    minTargetMinutes,
    maxTargetMinutes,
    'targetMinutes',
  );

  // ── Fast days ───────────────────────────────────────────────────────────

  /// Live logged fast days, oldest first. [from] is inclusive and [to]
  /// exclusive; either may be null for an open end.
  Stream<List<FastingDay>> watchFastingDays({DateTime? from, DateTime? to}) =>
      _daysQuery(from, to).watch();

  Future<List<FastingDay>> getFastingDays({DateTime? from, DateTime? to}) =>
      _daysQuery(from, to).get();

  SimpleSelectStatement<$FastingDaysTable, FastingDay> _daysQuery(
    DateTime? from,
    DateTime? to,
  ) {
    final q = select(fastingDays)..where((d) => d.deletedAt.isNull());
    if (from != null) q.where((d) => d.day.isBiggerOrEqualValue(from));
    if (to != null) q.where((d) => d.day.isSmallerThanValue(to));
    return q..orderBy([(d) => OrderingTerm(expression: d.day)]);
  }

  /// The live row for the calendar day of [day], or null.
  Future<FastingDay?> getFastingDay(DateTime day) =>
      (select(fastingDays)
            ..where((d) => d.day.equals(dayKey(day)) & d.deletedAt.isNull()))
          .getSingleOrNull();

  /// Logs the fast day for the calendar day of [day] and returns its id.
  ///
  /// The day is stored as local midnight. If a live row already exists for
  /// that day it is replaced in place (same id and `syncId`), so there is
  /// never more than one live row per day.
  Future<int> upsertFastingDay({
    required DateTime day,
    required String type,
    required int kcalTarget,
    required String status,
    String? notes,
  }) {
    final key = dayKey(day);
    return transaction(() async {
      final existing = await getFastingDay(key);
      if (existing != null) {
        await (update(
          fastingDays,
        )..where((d) => d.id.equals(existing.id))).write(
          FastingDaysCompanion(
            type: Value(type),
            kcalTarget: Value(kcalTarget),
            status: Value(status),
            notes: Value(notes),
          ),
        );
        return existing.id;
      }
      return into(fastingDays).insert(
        FastingDaysCompanion.insert(
          day: key,
          type: type,
          kcalTarget: Value(kcalTarget),
          status: Value(status),
          notes: Value(notes),
        ),
      );
    });
  }

  Future<int> deleteFastingDay(int id) =>
      (delete(fastingDays)..where((d) => d.id.equals(id))).go();

  /// Local midnight of [d]'s calendar day: the stored form of `day`.
  static DateTime dayKey(DateTime d) {
    final local = d.toLocal();
    return DateTime(local.year, local.month, local.day);
  }
}
