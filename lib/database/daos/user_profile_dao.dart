import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/user_profile_table.dart';

part 'user_profile_dao.g.dart';

@DriftAccessor(tables: [UserProfiles])
class UserProfileDao extends DatabaseAccessor<AppDatabase>
    with _$UserProfileDaoMixin {
  UserProfileDao(super.db);

  static const _id = 1;

  Stream<UserProfile?> watchProfile() =>
      (select(userProfiles)..where((t) => t.id.equals(_id)))
          .watchSingleOrNull();

  Future<UserProfile?> getProfile() =>
      (select(userProfiles)..where((t) => t.id.equals(_id)))
          .getSingleOrNull();

  Future<void> upsertProfile(UserProfilesCompanion companion) =>
      into(userProfiles).insertOnConflictUpdate(
        companion.copyWith(id: const Value(_id)),
      );

  // ── Fasting schedule (schema v32) ───────────────────────────────────────

  /// The profile's fasting schedule, or null when none is set (fasting off).
  Stream<FastingScheduleColumns?> watchFastingSchedule() => watchProfile()
      .map((p) => p == null ? null : FastingScheduleColumns.fromProfile(p))
      .map((s) => s != null && s.isSet ? s : null)
      .distinct();

  Future<FastingScheduleColumns?> getFastingSchedule() async {
    final p = await getProfile();
    if (p == null) return null;
    final s = FastingScheduleColumns.fromProfile(p);
    return s.isSet ? s : null;
  }

  /// Writes the fasting schedule columns, creating the profile row if needed.
  ///
  /// `fastingScheduleSince` (the projection's anchor, spec §5.3) is kept
  /// when the fast-day part of the schedule (days, type, kcal, calorie mode)
  /// is unchanged, and set to [now] (default: the current time) when it
  /// changes. [schedule]'s own `scheduleSince` is ignored.
  Future<void> saveFastingSchedule(
    FastingScheduleColumns schedule, {
    DateTime? now,
  }) =>
      transaction(() async {
        final current = await getProfile();
        final before =
            current == null ? null : FastingScheduleColumns.fromProfile(current);
        final since = before != null &&
                before.scheduleSince != null &&
                before.sameFastDays(schedule)
            ? before.scheduleSince
            : (schedule.hasFastDays ? (now ?? DateTime.now()) : null);
        await upsertProfile(UserProfilesCompanion(
          fastingProtocol: Value(schedule.protocol),
          fastingTargetMinutes: Value(schedule.targetMinutes),
          fastingStartMinuteOfDay: Value(schedule.startMinuteOfDay),
          fastDaysMask: Value(schedule.fastDaysMask),
          fastDayType: Value(schedule.fastDayType),
          fastDayKcal: Value(schedule.fastDayKcal),
          fastingCalorieMode: Value(schedule.calorieMode),
          fastingScheduleSince: Value(since),
          fastingRemindersEnabled: Value(schedule.remindersEnabled),
        ));
      });

  /// Clears the schedule (fasting off). Logged fasts and days are kept.
  Future<void> clearFastingSchedule() async {
    if (await getProfile() == null) return;
    await (update(userProfiles)..where((t) => t.id.equals(_id))).write(
      const UserProfilesCompanion(
        fastingProtocol: Value(null),
        fastingTargetMinutes: Value(null),
        fastingStartMinuteOfDay: Value(null),
        fastDaysMask: Value(null),
        fastDayType: Value(null),
        fastDayKcal: Value(null),
        fastingCalorieMode: Value(null),
        fastingScheduleSince: Value(null),
      ),
    );
  }
}

/// The fasting schedule columns of `user_profiles` (schema v32, spec §3.3),
/// as stored. The plain `FastingSchedule` model and its mapping live with the
/// fasting engine; this is only the row's view.
class FastingScheduleColumns {
  const FastingScheduleColumns({
    this.protocol,
    this.targetMinutes,
    this.startMinuteOfDay,
    this.fastDaysMask,
    this.fastDayType,
    this.fastDayKcal,
    this.calorieMode,
    this.scheduleSince,
    this.remindersEnabled = true,
  });

  factory FastingScheduleColumns.fromProfile(UserProfile p) =>
      FastingScheduleColumns(
        protocol: p.fastingProtocol,
        targetMinutes: p.fastingTargetMinutes,
        startMinuteOfDay: p.fastingStartMinuteOfDay,
        fastDaysMask: p.fastDaysMask,
        fastDayType: p.fastDayType,
        fastDayKcal: p.fastDayKcal,
        calorieMode: p.fastingCalorieMode,
        scheduleSince: p.fastingScheduleSince,
        remindersEnabled: p.fastingRemindersEnabled ?? true,
      );

  /// Default protocol for "Start fast" (`16_8`, …, `custom`); null = no
  /// timed fast.
  final String? protocol;
  final int? targetMinutes;

  /// Usual start time, minutes after local midnight (1200 = 20:00).
  final int? startMinuteOfDay;

  /// Planned fast days, bit 0 = Monday.
  final int? fastDaysMask;

  /// `modified`, `water` or `timeRestricted`.
  final String? fastDayType;
  final int? fastDayKcal;

  /// `rebank` or `extra`; null means `rebank`.
  final String? calorieMode;

  /// When the current fast-day schedule took effect.
  final DateTime? scheduleSince;
  final bool remindersEnabled;

  bool get hasTimedFast => protocol != null;
  bool get hasFastDays => (fastDaysMask ?? 0) != 0;

  /// A schedule exists (fasting on) when it has a timed fast or fast days.
  bool get isSet => hasTimedFast || hasFastDays;

  /// Whether [other] plans the same fast days (the projection's inputs).
  bool sameFastDays(FastingScheduleColumns other) =>
      (fastDaysMask ?? 0) == (other.fastDaysMask ?? 0) &&
      fastDayType == other.fastDayType &&
      fastDayKcal == other.fastDayKcal &&
      (calorieMode ?? 'rebank') == (other.calorieMode ?? 'rebank');

  @override
  bool operator ==(Object other) =>
      other is FastingScheduleColumns &&
      other.protocol == protocol &&
      other.targetMinutes == targetMinutes &&
      other.startMinuteOfDay == startMinuteOfDay &&
      other.fastDaysMask == fastDaysMask &&
      other.fastDayType == fastDayType &&
      other.fastDayKcal == fastDayKcal &&
      other.calorieMode == calorieMode &&
      other.scheduleSince == scheduleSince &&
      other.remindersEnabled == remindersEnabled;

  @override
  int get hashCode => Object.hash(
        protocol,
        targetMinutes,
        startMinuteOfDay,
        fastDaysMask,
        fastDayType,
        fastDayKcal,
        calorieMode,
        scheduleSince,
        remindersEnabled,
      );
}
