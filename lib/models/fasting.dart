/// Plain, immutable models for fasting (spec `docs/specs/2026-12-05-fasting.md`).
///
/// No Flutter, no Drift: the DAO layer maps rows onto these one-to-one
/// (`fasts` → [FastSpan], `fasting_days` → [FastDayLog], the `user_profiles`
/// fasting columns → [FastingSchedule]) and `FastingCalculations` works on
/// them only.
library;

/// Shortest and longest target a timed fast can have (spec §3.1).
const int kMinFastTargetMinutes = 60;
const int kMaxFastTargetMinutes = 72 * 60;

/// The kcal range and default for a `modified` fast day (spec §2).
const int kMinModifiedFastDayKcal = 200;
const int kMaxModifiedFastDayKcal = 800;
const int kDefaultModifiedFastDayKcal = 500;

/// Local midnight of [t]'s calendar day. Built from the date parts (never
/// by subtracting a [Duration]) so it stays correct across DST changes.
DateTime fastingDateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// Local midnight of the Monday that starts [t]'s plan week (Mon to Sun).
DateTime fastingWeekStartOf(DateTime t) =>
    DateTime(t.year, t.month, t.day - (t.weekday - DateTime.monday));

/// [day] moved by [n] calendar days, DST-safe.
DateTime fastingAddDays(DateTime day, int n) =>
    DateTime(day.year, day.month, day.day + n);

/// The timed-fast protocol (`fasts.protocol`, `user_profiles.fastingProtocol`).
/// Display only: a fast's `targetMinutes` is the truth (spec §3.1).
enum FastingProtocol {
  sixteenEight('16_8', 16 * 60, '16:8'),
  eighteenSix('18_6', 18 * 60, '18:6'),
  twentyFour('20_4', 20 * 60, '20:4'),
  omad('omad', 23 * 60, 'OMAD'),
  fullDay('24h', 24 * 60, '24 h'),
  thirtySixHours('36h', 36 * 60, '36 h'),
  custom('custom', null, 'Custom');

  const FastingProtocol(this.dbValue, this.defaultTargetMinutes, this.label);

  /// The stored text value.
  final String dbValue;

  /// The target a fast started with this protocol gets by default; null for
  /// [custom], whose target the user sets.
  final int? defaultTargetMinutes;

  /// Sentence-case label for the UI.
  final String label;

  /// Parses a stored value. Unknown text maps to [custom], so a newer
  /// protocol written by a later app version still loads.
  static FastingProtocol? fromDb(String? value) {
    if (value == null) return null;
    for (final p in values) {
      if (p.dbValue == value) return p;
    }
    return custom;
  }
}

/// What kind of fast day it is (spec §2).
enum FastDayType {
  /// A reduced-calorie day with its own kcal target (default 500).
  modified('modified'),

  /// 0 kcal.
  water('water'),

  /// Normal calories in a short window. Leaves the calorie maths alone but
  /// still counts for the weigh-in rule and training context.
  timeRestricted('timeRestricted');

  const FastDayType(this.dbValue);

  final String dbValue;

  /// Whether the day has its own (reduced) calorie target.
  bool get reducesCalories => this != timeRestricted;

  /// The day's own kcal target given the stored value: 0 for [water], null
  /// for [timeRestricted] (the plan's normal target applies), and [stored]
  /// (or the default) for [modified].
  int? kcalFor(int? stored) => switch (this) {
    modified => stored ?? kDefaultModifiedFastDayKcal,
    water => 0,
    timeRestricted => null,
  };

  static FastDayType? fromDb(String? value) {
    for (final t in values) {
      if (t.dbValue == value) return t;
    }
    return null;
  }
}

/// What happened on a logged fast day (`fasting_days.status`).
enum FastDayStatus {
  done('done'),

  /// The user ate normally.
  broken('broken'),

  /// A planned day that was not fasted.
  skipped('skipped');

  const FastDayStatus(this.dbValue);

  final String dbValue;

  static FastDayStatus fromDb(String? value) {
    for (final s in values) {
      if (s.dbValue == value) return s;
    }
    return done;
  }
}

/// How fast days affect the calorie targets (spec §5.1).
enum FastingCalorieMode {
  /// Fast days move calories to the eating days; the pace stays the same.
  rebank('rebank'),

  /// Fast days are an extra deficit on top of the plan (lose plans only).
  extra('extra');

  const FastingCalorieMode(this.dbValue);

  final String dbValue;

  /// Null or unknown text maps to [rebank], the default.
  static FastingCalorieMode fromDb(String? value) =>
      value == extra.dbValue ? extra : rebank;
}

/// A timed fast (a `fasts` row).
class FastSpan {
  final int id;
  final DateTime startedAt;

  /// Null while the fast is running.
  final DateTime? endedAt;
  final int targetMinutes;
  final FastingProtocol protocol;
  final String? notes;

  const FastSpan({
    required this.id,
    required this.startedAt,
    this.endedAt,
    required this.targetMinutes,
    required this.protocol,
    this.notes,
  });

  bool get isOpen => endedAt == null;

  Duration get target => Duration(minutes: targetMinutes);

  /// When the fast reaches its target.
  DateTime get targetEndsAt => startedAt.add(target);

  /// Length of the fast at [now] (its full length once it has ended).
  /// Never negative.
  Duration durationAt(DateTime now) {
    final end = endedAt ?? now;
    final d = end.difference(startedAt);
    return d.isNegative ? Duration.zero : d;
  }

  /// Whether the fast had reached its target by [now] (or by its end).
  bool reachedTargetAt(DateTime now) => durationAt(now) >= target;
}

/// A logged fast day (a `fasting_days` row). A planned fast day has no row
/// until the user logs it; see `FastingCalculations.resolveFastDay`.
class FastDayLog {
  final int id;

  /// Local midnight of the day.
  final DateTime day;
  final FastDayType type;

  /// 0 for [FastDayType.water]; ignored for [FastDayType.timeRestricted].
  final int kcalTarget;
  final FastDayStatus status;
  final String? notes;

  const FastDayLog({
    required this.id,
    required this.day,
    required this.type,
    required this.kcalTarget,
    required this.status,
    this.notes,
  });
}

/// The user's fasting schedule: the fasting columns of `user_profiles`
/// (spec §3.3), one field per column. All nullable there; no schedule means
/// the feature is off for this user.
class FastingSchedule {
  /// The default protocol for "Start fast"; null = no timed fasts.
  final FastingProtocol? protocol;

  /// The default target; null falls back to the protocol's.
  final int? targetMinutes;

  /// The usual start time in minutes after midnight (1200 = 20:00).
  final int? startMinuteOfDay;

  /// Weekday bitmask of planned fast days, bit 0 = Monday (the
  /// `daily_tasks.reminderDays` convention). 0 = no fast days.
  final int fastDaysMask;

  /// The type of planned fast days; null with a non-zero mask means
  /// [FastDayType.modified].
  final FastDayType? fastDayType;

  /// The kcal target of planned `modified` fast days.
  final int? fastDayKcal;
  final FastingCalorieMode calorieMode;

  /// When the current fast-day schedule took effect. Planned fast days
  /// before it do not exist. Null = always.
  final DateTime? since;
  final bool remindersEnabled;

  const FastingSchedule({
    this.protocol,
    this.targetMinutes,
    this.startMinuteOfDay,
    this.fastDaysMask = 0,
    this.fastDayType,
    this.fastDayKcal,
    this.calorieMode = FastingCalorieMode.rebank,
    this.since,
    this.remindersEnabled = true,
  });

  bool get hasTimedFast => protocol != null;

  bool get hasFastDays => fastDaysMask & 0x7f != 0;

  /// Whether there is anything scheduled at all.
  bool get isActive => hasTimedFast || hasFastDays;

  /// Fast days but no timed fasts: the streak becomes weekly adherence.
  bool get isFastDayOnly => hasFastDays && !hasTimedFast;

  /// The target "Start fast" uses, or null without a timed protocol.
  int? get defaultTargetMinutes =>
      targetMinutes ?? protocol?.defaultTargetMinutes;

  FastDayType get plannedFastDayType => fastDayType ?? FastDayType.modified;

  /// The planned fast days' own kcal target (null for time-restricted).
  int? get plannedFastDayKcal => plannedFastDayType.kcalFor(fastDayKcal);

  /// Number of planned fast days per week.
  int get fastDaysPerWeek {
    var n = 0;
    for (var bit = 0; bit < 7; bit++) {
      if (fastDaysMask & (1 << bit) != 0) n++;
    }
    return n;
  }

  /// Whether the schedule plans a fast on [weekday] (`DateTime.monday`..
  /// `DateTime.sunday`).
  bool plansWeekday(int weekday) =>
      fastDaysMask & (1 << (weekday - DateTime.monday)) != 0;

  /// Whether [day] is a planned fast day: its weekday is in the mask and it
  /// is not before [since].
  bool isPlannedFastDay(DateTime day) {
    if (!hasFastDays || !plansWeekday(day.weekday)) return false;
    final s = since;
    return s == null || !fastingDateOnly(day).isBefore(fastingDateOnly(s));
  }
}

/// A fast day after logs and the schedule are combined: either a planned
/// day, a logged day, or both.
class ResolvedFastDay {
  final DateTime day;
  final FastDayType type;

  /// The day's own kcal target; null for time-restricted days.
  final int? kcal;

  /// Whether the schedule plans this day.
  final bool planned;

  /// The row, if the day has been logged.
  final FastDayLog? log;

  const ResolvedFastDay({
    required this.day,
    required this.type,
    required this.kcal,
    required this.planned,
    this.log,
  });

  /// Null while a planned day has no row.
  FastDayStatus? get status => log?.status;

  /// Whether the day is (or was) fasted. A planned day with no row counts
  /// as fasted: fasting is the default and the user logs the exceptions
  /// (spec §10.1).
  bool get isFasting => log == null || log!.status == FastDayStatus.done;
}

/// What is happening right now (spec §4 `currentState`).
sealed class FastingNow {
  const FastingNow();
}

/// No schedule and no running fast.
class FastingOff extends FastingNow {
  const FastingOff();
}

/// A timed fast is running.
class FastingActive extends FastingNow {
  final FastSpan span;
  final Duration elapsed;
  final Duration target;
  final DateTime endsAt;

  const FastingActive({
    required this.span,
    required this.elapsed,
    required this.target,
    required this.endsAt,
  });

  bool get reachedTarget => elapsed >= target;

  /// 0..1 of the target, for the ring.
  double get progress => target.inSeconds <= 0
      ? 1
      : (elapsed.inSeconds / target.inSeconds).clamp(0.0, 1.0);
}

/// Today is a fast day (and no timed fast is running).
class FastingFastDay extends FastingNow {
  final FastDayType type;

  /// The day's own kcal target; null for time-restricted days.
  final int? kcal;

  /// The row, once the day has been logged.
  final FastDayLog? log;

  const FastingFastDay({required this.type, required this.kcal, this.log});
}

/// Not fasting; [nextFastAt] is when the next timed fast or fast day is due.
class FastingEating extends FastingNow {
  final DateTime? nextFastAt;

  const FastingEating({this.nextFastAt});
}

/// The streak shown on the fasting card (spec §4 `streak`).
sealed class FastingStreak {
  const FastingStreak();
}

/// Consecutive days with a completed fast.
class FastingDayStreak extends FastingStreak {
  final int days;
  const FastingDayStreak(this.days);
}

/// Fast-day-only schedules: "2 / 2 this week".
class FastingWeeklyAdherence extends FastingStreak {
  final int done;
  final int planned;
  const FastingWeeklyAdherence({required this.done, required this.planned});
}

/// Timed-fast statistics (spec §4 `stats`).
class FastingStats {
  /// The longest finished fast ever; null with none.
  final Duration? longest;

  /// The mean length of fasts that ended in the window; null with none.
  final Duration? average;

  /// Share (0..1) of fasts that ended in the window and reached their
  /// target; null with none.
  final double? completionRate;

  /// Number of fasts that ended in the window.
  final int count;

  const FastingStats({
    this.longest,
    this.average,
    this.completionRate,
    this.count = 0,
  });
}

/// Macros for one day, in grams.
class DayMacros {
  final double proteinG;
  final double fatG;
  final double carbsG;

  const DayMacros({
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
  });

  static const zero = DayMacros(proteinG: 0, fatG: 0, carbsG: 0);
}

/// One day's calorie (and macro) target in the plan week (spec §5.1).
class DayTarget {
  /// Local midnight.
  final DateTime day;
  final double kcal;

  /// The fast-day type when the day is fasted; null on an eating day
  /// (including a broken or skipped fast day).
  final FastDayType? fastDayType;

  /// Before today: its target is fixed.
  final bool isPast;

  /// An eating day held at the 1.35 T cap; the rest is extra deficit.
  final bool capped;

  /// An eating day held at the T floor; the week ends over budget.
  final bool floored;

  /// Null when the caller passed no macro rule.
  final DayMacros? macros;

  const DayTarget({
    required this.day,
    required this.kcal,
    this.fastDayType,
    this.isPast = false,
    this.capped = false,
    this.floored = false,
    this.macros,
  });

  bool get isFastDay => fastDayType != null;
}

/// Why a weigh-in counts as fasted (spec §5.2).
enum FastedWeighInReason {
  /// A timed fast of at least `kFastedWeighInMinHours` was running or had
  /// just ended.
  timedFast,

  /// On a `modified` or `water` fast day.
  fastDay,

  /// Before 12:00 on the morning after a `modified` or `water` fast day.
  morningAfterFastDay,

  /// After 12:00 on a time-restricted day.
  timeRestrictedDay,

  /// The user said so (`bodyweight_entries.fastedOverride == true`).
  override,
}

/// The outcome of the §5.2 rule for one weigh-in.
class FastedWeighInCheck {
  final bool fasted;
  final FastedWeighInReason? reason;

  /// For [FastedWeighInReason.timedFast]: the fast's length at the weigh-in
  /// ("came after a 22 h fast").
  final Duration? fastLength;

  /// True when `fastedOverride` decided it, either way.
  final bool overridden;

  const FastedWeighInCheck({
    required this.fasted,
    this.reason,
    this.fastLength,
    this.overridden = false,
  });

  static const notFasted = FastedWeighInCheck(fasted: false);
}

/// Fasting context for a training session (spec §5.4).
class TrainingFastContext {
  /// Minutes into a running timed fast; null without one.
  final int? fastedMinutes;

  /// The fast day the session falls on, if any.
  final FastDayType? fastDayType;

  const TrainingFastContext({this.fastedMinutes, this.fastDayType});

  bool get isFasted => fastedMinutes != null || fastDayType != null;
}

/// One finished session's volume, for the fasted-vs-fed comparison.
class SessionVolumeSample {
  final int templateId;
  final DateTime date;
  final double volume;

  /// `workout_sessions.fastedMinutes`; null = fed.
  final int? fastedMinutes;

  const SessionVolumeSample({
    required this.templateId,
    required this.date,
    required this.volume,
    this.fastedMinutes,
  });

  bool get isFasted => fastedMinutes != null;
}

/// The fasted-vs-fed volume comparison (spec §5.4).
class FastedVsFed {
  /// Fasted sessions in the window.
  final int fastedSessions;

  /// Templates with enough fasted and fed sessions to compare.
  final int comparedTemplates;

  /// Mean of the per-template volume ratios minus 1 (−0.04 = "−4 %");
  /// null when no template meets the minimums ("Not enough fasted sessions
  /// to compare yet").
  final double? volumeChange;

  const FastedVsFed({
    required this.fastedSessions,
    required this.comparedTemplates,
    this.volumeChange,
  });

  bool get hasComparison => volumeChange != null;
}

/// One day of the week strip ("This week" `DayDots`).
class FastingDayMark {
  final DateTime day;

  /// A timed fast that ended this day reached its target (a fast counts on
  /// the day it ended).
  final bool timedFastReached;

  /// The longest timed fast that ended this day.
  final FastSpan? longestFast;

  /// The fast day on this day, if any.
  final ResolvedFastDay? fastDay;

  /// After today.
  final bool isFuture;

  /// The dot is filled: a target reached, or a fast day done (a planned day
  /// counts once it has passed, or as soon as it is logged done).
  final bool success;

  const FastingDayMark({
    required this.day,
    required this.timedFastReached,
    this.longestFast,
    this.fastDay,
    required this.isFuture,
    required this.success,
  });
}
