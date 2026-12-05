import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/daos/fasting_dao.dart';
import '../database/daos/fasting_mappers.dart';
import '../database/daos/user_profile_dao.dart';
import '../models/fasting.dart';
import 'database_provider.dart';

/// A fast shorter than this when it ends is discarded, not saved: it was a
/// mis-tap (fasting spec §6.1).
const Duration kMinSavedFastLength = Duration(minutes: 1);

/// The fallback target for "Start fast" when neither the caller nor the
/// schedule gives one (16 h).
const int kDefaultFastTargetMinutes = 16 * 60;

/// What happened when a fast was ended.
enum EndFastResult {
  /// The fast was saved with its end time.
  saved,

  /// It ran for under [kMinSavedFastLength], so the row was deleted.
  discarded,

  /// No such fast.
  missing,
}

/// Writes for fasting (spec §6): timed fasts, logged fast days and the
/// schedule. DB-only: notifications are rescheduled elsewhere by watching
/// the data (F8), and nothing here checks the feature flag; the screens
/// that call these are gated instead.
class FastingActions {
  const FastingActions(this.ref);

  final Ref ref;

  AppDatabase get _db => ref.read(databaseProvider);

  Future<FastingSchedule?> _schedule() async =>
      (await _db.userProfileDao.getFastingSchedule())?.toModel();

  // ── Timed fasts ─────────────────────────────────────────────────────────

  /// Starts a fast at [at] (default now) and returns its id.
  ///
  /// [protocol] and [targetMinutes] default to the schedule's; a protocol
  /// given without a target uses that protocol's own length. With neither
  /// (no timed schedule, or `custom` without a target) the target is 16 h.
  /// The target is clamped to 1 h .. 72 h.
  ///
  /// Throws [FastAlreadyRunningException] while another fast is running.
  Future<int> startFast({
    DateTime? at,
    FastingProtocol? protocol,
    int? targetMinutes,
    String? notes,
  }) async {
    final schedule = await _schedule();
    final p = protocol ?? schedule?.protocol ?? FastingProtocol.sixteenEight;
    final target =
        targetMinutes ??
        (protocol == null
            ? schedule?.defaultTargetMinutes
            : protocol.defaultTargetMinutes) ??
        p.defaultTargetMinutes ??
        kDefaultFastTargetMinutes;
    return _db.fastingDao.startFast(
      startedAt: at ?? DateTime.now(),
      targetMinutes: target.clamp(kMinFastTargetMinutes, kMaxFastTargetMinutes),
      protocol: p.dbValue,
      notes: notes,
    );
  }

  /// Ends fast [id] at [at] (default now). A fast that would end less than
  /// [kMinSavedFastLength] after it started is deleted instead (spec §6.1).
  Future<EndFastResult> endFast(int id, {DateTime? at}) async {
    final row = await _db.fastingDao.getFast(id);
    if (row == null) return EndFastResult.missing;
    final end = at ?? DateTime.now();
    if (end.difference(row.startedAt) < kMinSavedFastLength) {
      await _db.fastingDao.deleteFast(id);
      return EndFastResult.discarded;
    }
    await _db.fastingDao.endFast(id, end);
    return EndFastResult.saved;
  }

  /// Rewrites fast [id] from the edit sheet: its start, its end (null keeps
  /// a running fast running), its target and its notes (blank clears them).
  ///
  /// Throws [ArgumentError] when [endedAt] is not after [startedAt], and
  /// [FastAlreadyRunningException] when clearing the end would leave two
  /// fasts running.
  Future<void> editFast(
    int id, {
    required DateTime startedAt,
    required DateTime? endedAt,
    required int targetMinutes,
    String? notes,
  }) async {
    if (endedAt != null && !endedAt.isAfter(startedAt)) {
      throw ArgumentError.value(endedAt, 'endedAt', 'must be after startedAt');
    }
    final trimmed = notes?.trim();
    await _db.fastingDao.updateFast(
      id,
      FastsCompanion(
        startedAt: Value(startedAt),
        endedAt: Value(endedAt),
        targetMinutes: Value(
          targetMinutes.clamp(kMinFastTargetMinutes, kMaxFastTargetMinutes),
        ),
        notes: Value(trimmed == null || trimmed.isEmpty ? null : trimmed),
      ),
    );
  }

  Future<void> deleteFast(int id) => _db.fastingDao.deleteFast(id);

  // ── Fast days ───────────────────────────────────────────────────────────

  /// Logs the fast day on [day] as [status]. [type] and [kcal] default to
  /// the day's existing row, then to the schedule's planned type and kcal.
  /// Returns the row id.
  Future<int> logFastDay(
    DateTime day,
    FastDayStatus status, {
    FastDayType? type,
    int? kcal,
    String? notes,
  }) async {
    final existing = await _db.fastingDao.getFastingDay(day);
    final schedule = await _schedule();
    final t =
        type ??
        FastDayType.fromDb(existing?.type) ??
        schedule?.plannedFastDayType ??
        FastDayType.modified;
    final k =
        t.kcalFor(
          kcal ??
              (existing != null && existing.type == t.dbValue
                  ? existing.kcalTarget
                  : schedule?.fastDayKcal),
        ) ??
        0;
    return _db.fastingDao.upsertFastingDay(
      day: day,
      type: t.dbValue,
      kcalTarget: k,
      status: status.dbValue,
      notes: notes ?? existing?.notes,
    );
  }

  /// Removes a logged fast day. A planned day goes back to its default
  /// (fasted once it has passed).
  Future<void> deleteFastDay(int id) => _db.fastingDao.deleteFastingDay(id);

  // ── Schedule ────────────────────────────────────────────────────────────

  /// Saves the schedule, or clears it when it plans nothing (no timed fast
  /// and no fast days). Goes through `UserProfileDao.saveFastingSchedule`,
  /// which moves `fastingScheduleSince` only when the fast days change.
  Future<void> saveSchedule(FastingSchedule schedule, {DateTime? now}) {
    if (!schedule.isActive) return clearSchedule();
    final hasDays = schedule.hasFastDays;
    final type = schedule.plannedFastDayType;
    return _db.userProfileDao.saveFastingSchedule(
      FastingScheduleColumns(
        protocol: schedule.protocol?.dbValue,
        targetMinutes: schedule.protocol == null
            ? null
            : schedule.targetMinutes,
        startMinuteOfDay: schedule.startMinuteOfDay,
        fastDaysMask: schedule.fastDaysMask & 0x7f,
        fastDayType: hasDays ? type.dbValue : null,
        fastDayKcal: hasDays && type == FastDayType.modified
            ? (schedule.fastDayKcal ?? kDefaultModifiedFastDayKcal)
            : null,
        calorieMode: schedule.calorieMode.dbValue,
        remindersEnabled: schedule.remindersEnabled,
      ),
      now: now,
    );
  }

  /// Turns fasting off. Logged fasts and days are kept.
  Future<void> clearSchedule() => _db.userProfileDao.clearFastingSchedule();
}

final fastingActionsProvider = Provider<FastingActions>(FastingActions.new);
