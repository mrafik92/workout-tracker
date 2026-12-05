import '../../models/fasting.dart';
import '../app_database.dart';
import 'user_profile_dao.dart';

/// Drift rows → the fasting engine's plain models (`lib/models/fasting.dart`).
/// The engine never sees Drift types; providers map through these.

extension FastRowToModel on Fast {
  FastSpan toModel() => FastSpan(
    id: id,
    startedAt: startedAt,
    endedAt: endedAt,
    targetMinutes: targetMinutes,
    protocol: FastingProtocol.fromDb(protocol) ?? FastingProtocol.custom,
    notes: notes,
  );
}

extension FastingDayRowToModel on FastingDay {
  FastDayLog toModel() => FastDayLog(
    id: id,
    day: day,
    // Unknown text from a newer app version reads as the default type.
    type: FastDayType.fromDb(type) ?? FastDayType.modified,
    kcalTarget: kcalTarget,
    status: FastDayStatus.fromDb(status),
    notes: notes,
  );
}

extension FastingScheduleColumnsToModel on FastingScheduleColumns {
  /// The schedule, or null when none is set (fasting off).
  FastingSchedule? toModel() {
    if (!isSet) return null;
    return FastingSchedule(
      protocol: FastingProtocol.fromDb(protocol),
      targetMinutes: targetMinutes,
      startMinuteOfDay: startMinuteOfDay,
      fastDaysMask: fastDaysMask ?? 0,
      fastDayType: FastDayType.fromDb(fastDayType),
      fastDayKcal: fastDayKcal,
      calorieMode: FastingCalorieMode.fromDb(calorieMode),
      since: scheduleSince,
      remindersEnabled: remindersEnabled,
    );
  }
}
