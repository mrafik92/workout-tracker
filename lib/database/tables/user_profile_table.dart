import 'package:drift/drift.dart';
import 'sync_columns_mixin.dart';

class UserProfiles extends Table with SyncColumnsMixin {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withDefault(const Constant(''))();
  // male | female | other
  TextColumn get gender => text().withDefault(const Constant('male'))();
  IntColumn get age => integer().nullable()();
  RealColumn get heightCm => real().nullable()();
  RealColumn get weightKg => real().nullable()();
  RealColumn get targetWeightKg => real().nullable()();
  // lose | build | maintain | fitness
  TextColumn get fitnessGoal => text().withDefault(const Constant('maintain'))();
  // sedentary | light | moderate | active | athletic
  TextColumn get activityLevel => text().withDefault(const Constant('moderate'))();
  // kg/week pace (0.25, 0.5, 0.75, 1.0 for lose; 0.1, 0.25, 0.5, 0.75 for build)
  RealColumn get weeklyRateKg => real().nullable()();

  // ── Weight Goal Coaching Loop (schema v19) ──────────────────────────────
  // All nullable/additive: no active plan means these stay null.
  DateTimeColumn get planStartDate => dateTime().nullable()();
  RealColumn get planStartWeightKg => real().nullable()();
  DateTimeColumn get planTargetDate => dateTime().nullable()();
  // Days between planned weigh-ins (3, 7, 14, or custom).
  IntColumn get weighInIntervalDays => integer().nullable()();
  BoolColumn get weighInRemindersEnabled =>
      boolean().nullable().withDefault(const Constant(true))();
  DateTimeColumn get weighInLastReminderAt => dateTime().nullable()();

  // ── Fasting schedule (schema v32) ───────────────────────────────────────
  // All nullable/additive: no schedule means fasting is off.
  // Default protocol for "Start fast": 16_8 | 18_6 | 20_4 | omad | 24h | 36h | custom.
  TextColumn get fastingProtocol => text().nullable()();
  IntColumn get fastingTargetMinutes => integer().nullable()();
  // Usual start time in minutes after local midnight (1200 = 20:00).
  IntColumn get fastingStartMinuteOfDay => integer().nullable()();
  // Planned fast days, bit 0 = Monday (same as daily_tasks.reminderDays).
  IntColumn get fastDaysMask => integer().nullable()();
  // modified | water | timeRestricted
  TextColumn get fastDayType => text().nullable()();
  IntColumn get fastDayKcal => integer().nullable()();
  // rebank (default when null) | extra
  TextColumn get fastingCalorieMode => text().nullable()();
  // When the current fast-day schedule took effect; the projection's anchor.
  DateTimeColumn get fastingScheduleSince => dateTime().nullable()();
  BoolColumn get fastingRemindersEnabled =>
      boolean().nullable().withDefault(const Constant(true))();
}
