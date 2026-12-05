import 'dart:math';

import '../models/fasting.dart';

// ── Tunable constants (spec §10; tuned in the owner's round, F9) ──────────

/// A timed fast this long or longer makes a weigh-in fasted (spec §5.2).
/// A normal 16:8 morning weigh-in stays under it on purpose: that is the
/// baseline the weight plan was built on.
const double kFastedWeighInMinHours = 20;

/// A weigh-in up to this many hours after such a fast ended still counts as
/// fasted (spec §5.2).
const double kFastedWeighInAfterHours = 12;

/// The hour that splits a day for the weigh-in rule: the morning after a
/// `modified`/`water` fast day is before it, and a time-restricted day
/// counts from it on (spec §5.2).
const int kFastedWeighInNoonHour = 12;

/// In `rebank` mode an eating day gets at most this multiple of the plan's
/// daily target `T`; anything above it is extra deficit (spec §5.1, §10.3).
const double kRebankEatingCapFactor = 1.35;

/// kcal per kg of bodyweight change, for the `extra` mode pace (spec §5.3).
const double kKcalPerKgBodyweight = 7700;

/// Modified fast days put protein first: at most this share of the day's
/// kcal, and never more than the plan's protein (spec §5.1).
const double kModifiedFastDayProteinShare = 0.6;

/// Share of a modified fast day's kcal that goes to fat (spec §5.1).
const double kModifiedFastDayFatShare = 0.25;

/// Window for the stats' average and completion rate (spec §4).
const int kFastingStatsWindowDays = 30;

/// Fasted vs fed (spec §5.4): a template is compared only with at least
/// this many fasted and this many fed sessions in the window.
const int kFastedVsFedMinFastedSessions = 2;
const int kFastedVsFedMinFedSessions = 2;
const int kFastedVsFedWindowDays = 90;

/// Upper bound on how far back a day streak walks, so a schedule that
/// plans every day without a `since` cannot loop forever.
const int _kMaxStreakDays = 3660;

/// The fasting engine: every rule of spec §5.1, §5.2 and §5.4, and the
/// `extra`-mode pace of §5.3. Pure and side-effect free; `now` is always a
/// parameter. All dates are local; days are compared by calendar date, so
/// DST changes never shift a day.
class FastingCalculations {
  const FastingCalculations._();

  // ── Fast days ──────────────────────────────────────────────────────────

  /// The fast day on [day], combining the logs and the schedule: the row if
  /// there is one, else the planned day, else null.
  static ResolvedFastDay? resolveFastDay(
    DateTime day,
    FastingSchedule? schedule,
    List<FastDayLog> days,
  ) => _DayIndex(days).resolve(day, schedule);

  // ── Current state ──────────────────────────────────────────────────────

  /// What is happening at [now]: a running timed fast wins, then a fast day,
  /// then eating (with the next fast), else off (spec §4).
  static FastingNow currentState(
    FastingSchedule? schedule,
    List<FastSpan> spans,
    List<FastDayLog> days,
    DateTime now,
  ) {
    final open = _openSpanAt(spans, now);
    if (open != null) {
      return FastingActive(
        span: open,
        elapsed: open.durationAt(now),
        target: open.target,
        endsAt: open.targetEndsAt,
      );
    }
    final index = _DayIndex(days);
    final today = index.resolve(now, schedule);
    if (today != null && today.isFasting) {
      return FastingFastDay(type: today.type, kcal: today.kcal, log: today.log);
    }
    if (schedule == null || !schedule.isActive) return const FastingOff();
    return FastingEating(nextFastAt: _nextFastAt(schedule, index, now));
  }

  /// The next timed-fast start (from `startMinuteOfDay`) or fast day
  /// (local midnight), whichever is sooner; null when neither is known.
  static DateTime? _nextFastAt(
    FastingSchedule schedule,
    _DayIndex index,
    DateTime now,
  ) {
    DateTime? best;
    final minute = schedule.startMinuteOfDay;
    if (schedule.hasTimedFast && minute != null) {
      final today = fastingDateOnly(now);
      var at = DateTime(today.year, today.month, today.day, 0, minute);
      if (!at.isAfter(now)) {
        at = DateTime(today.year, today.month, today.day + 1, 0, minute);
      }
      best = at;
    }
    if (schedule.hasFastDays) {
      final today = fastingDateOnly(now);
      for (var i = 1; i <= 7; i++) {
        final day = fastingAddDays(today, i);
        final fd = index.resolve(day, schedule);
        if (fd != null && fd.isFasting) {
          if (best == null || day.isBefore(best)) best = day;
          break;
        }
      }
    }
    return best;
  }

  static FastSpan? _openSpanAt(List<FastSpan> spans, DateTime now) {
    FastSpan? open;
    for (final s in spans) {
      if (!s.isOpen || s.startedAt.isAfter(now)) continue;
      if (open == null || s.startedAt.isAfter(open.startedAt)) open = s;
    }
    return open;
  }

  // ── Streak, stats, the week strip ──────────────────────────────────────

  /// Consecutive days with a completed fast (spec §4). A timed fast counts
  /// on the day it ended, when it reached its target; a fast day counts once
  /// it has passed (or as soon as it is logged done). A day with neither
  /// breaks the streak, except today until it is over.
  ///
  /// Fast-day-only schedules get [FastingWeeklyAdherence] for the plan week
  /// containing [now] instead.
  static FastingStreak streak(
    List<FastSpan> spans,
    List<FastDayLog> days,
    FastingSchedule? schedule,
    DateTime now,
  ) {
    final index = _DayIndex(days);
    if (schedule != null && schedule.isFastDayOnly) {
      return _weeklyAdherence(index, schedule, now);
    }
    final reached = <DateTime>{
      for (final s in spans)
        if (s.endedAt != null &&
            !s.endedAt!.isAfter(now) &&
            s.reachedTargetAt(now))
          fastingDateOnly(s.endedAt!),
    };
    final today = fastingDateOnly(now);
    bool counts(DateTime day) =>
        reached.contains(day) ||
        _fastDayDone(index.resolve(day, schedule), day, today);

    var day = counts(today) ? today : fastingAddDays(today, -1);
    var n = 0;
    while (n < _kMaxStreakDays && counts(day)) {
      n++;
      day = fastingAddDays(day, -1);
    }
    return FastingDayStreak(n);
  }

  /// A fast day that is done: logged done, or fasted (no row) and passed.
  static bool _fastDayDone(ResolvedFastDay? fd, DateTime day, DateTime today) {
    if (fd == null || !fd.isFasting) return false;
    return fd.log != null || day.isBefore(today);
  }

  static FastingWeeklyAdherence _weeklyAdherence(
    _DayIndex index,
    FastingSchedule schedule,
    DateTime now,
  ) {
    final start = fastingWeekStartOf(now);
    final today = fastingDateOnly(now);
    var done = 0;
    var planned = 0;
    for (var i = 0; i < 7; i++) {
      final day = fastingAddDays(start, i);
      final fd = index.resolve(day, schedule);
      if (fd == null) continue;
      // An unplanned day counts only when it was fasted.
      if (!fd.planned && !fd.isFasting) continue;
      planned++;
      if (_fastDayDone(fd, day, today)) done++;
    }
    return FastingWeeklyAdherence(done: done, planned: planned);
  }

  /// Longest fast ever, plus the average length and completion rate of the
  /// fasts that ended in the last [windowDays] days (spec §4).
  static FastingStats stats(
    List<FastSpan> spans,
    DateTime now, {
    int windowDays = kFastingStatsWindowDays,
  }) {
    final finished = [
      for (final s in spans)
        if (s.endedAt != null && !s.endedAt!.isAfter(now)) s,
    ];
    if (finished.isEmpty) return const FastingStats();
    final longest = finished
        .map((s) => s.durationAt(now))
        .reduce((a, b) => a >= b ? a : b);
    final from = DateTime(
      now.year,
      now.month,
      now.day - windowDays,
      now.hour,
      now.minute,
      now.second,
    );
    final recent = [
      for (final s in finished)
        if (s.endedAt!.isAfter(from)) s,
    ];
    if (recent.isEmpty) return FastingStats(longest: longest);
    final totalSeconds = recent.fold<int>(
      0,
      (sum, s) => sum + s.durationAt(now).inSeconds,
    );
    final reached = recent.where((s) => s.reachedTargetAt(now)).length;
    return FastingStats(
      longest: longest,
      average: Duration(seconds: (totalSeconds / recent.length).round()),
      completionRate: reached / recent.length,
      count: recent.length,
    );
  }

  /// The seven days of the plan week starting at [weekStart] for the "This
  /// week" strip. A timed fast belongs to the day it ended, so a fast from
  /// Sunday night to Monday noon fills Monday of the next week.
  static List<FastingDayMark> weekMarks(
    DateTime weekStart,
    List<FastSpan> spans,
    List<FastDayLog> days,
    FastingSchedule? schedule,
    DateTime now,
  ) {
    final index = _DayIndex(days);
    final start = fastingWeekStartOf(weekStart);
    final today = fastingDateOnly(now);
    return [
      for (var i = 0; i < 7; i++)
        _markFor(fastingAddDays(start, i), spans, index, schedule, now, today),
    ];
  }

  static FastingDayMark _markFor(
    DateTime day,
    List<FastSpan> spans,
    _DayIndex index,
    FastingSchedule? schedule,
    DateTime now,
    DateTime today,
  ) {
    FastSpan? longest;
    var reached = false;
    for (final s in spans) {
      final end = s.endedAt;
      if (end == null || end.isAfter(now) || fastingDateOnly(end) != day) {
        continue;
      }
      if (s.reachedTargetAt(now)) reached = true;
      if (longest == null || s.durationAt(now) > longest.durationAt(now)) {
        longest = s;
      }
    }
    final fd = index.resolve(day, schedule);
    return FastingDayMark(
      day: day,
      timedFastReached: reached,
      longestFast: longest,
      fastDay: fd,
      isFuture: day.isAfter(today),
      success: reached || _fastDayDone(fd, day, today),
    );
  }

  // ── Calories and macros (§5.1) ─────────────────────────────────────────

  /// The seven days' kcal (and macros) for the plan week starting at
  /// [weekStart] (normalised to its Monday), given the plan's daily target
  /// [baseKcal] (`T`).
  ///
  /// - `extra` (lose plans only; any other [goalDirection] re-banks): eating
  ///   days stay at `T`, fast days get their own target.
  /// - `rebank`: the week's budget `7T` minus the fast days is spread over
  ///   the eating days, each clamped to `[T, 1.35 T]`. Days before [now] are
  ///   fixed at the target they had on the day: each is replayed with the
  ///   logs of the days before it and the schedule for the days after it.
  ///   Today and later share what is left, using everything logged so far,
  ///   so a broken or skipped fast day takes calories away from later days
  ///   instead of adding a debt.
  ///
  /// A fast day is a planned day with no row (fasted by default) or a row
  /// with status `done`; a broken or skipped day is an eating day. A
  /// time-restricted day gets `T`.
  ///
  /// [eatingMacros] is the plan's macro rule for a given day's calories
  /// (`WeightGoalCalculations.macrosFor` with a calorie override). Eating
  /// and time-restricted days use it; modified fast days put protein first
  /// with the plan's protein taken from `eatingMacros(T)`; water days are 0.
  /// Without it, [DayTarget.macros] is null.
  static List<DayTarget> dayTargets({
    required DateTime weekStart,
    required double baseKcal,
    required FastingSchedule? schedule,
    required List<FastDayLog> days,
    required FastingCalorieMode mode,
    required String goalDirection,
    required DateTime now,
    DayMacros Function(double kcal)? eatingMacros,
  }) {
    final t = baseKcal;
    final start = fastingWeekStartOf(weekStart);
    final today = fastingDateOnly(now);
    final index = _DayIndex(days);
    final weekDays = [for (var i = 0; i < 7; i++) fastingAddDays(start, i)];

    // What is known now (the logs) and what was planned (the schedule).
    final known = [
      for (final d in weekDays) _dayKind(index.resolve(d, schedule)),
    ];
    final planned = [
      for (final d in weekDays)
        _dayKind(const _DayIndex.empty().resolve(d, schedule)),
    ];

    final rebank = mode == FastingCalorieMode.rebank || goalDirection != 'lose';
    final kcal = List<double>.filled(7, t);
    final capped = List<bool>.filled(7, false);
    final floored = List<bool>.filled(7, false);

    if (!rebank) {
      for (var i = 0; i < 7; i++) {
        kcal[i] = known[i].fixedKcal(t) ?? t;
      }
    } else {
      var firstOpen = 0;
      while (firstOpen < 7 && weekDays[firstOpen].isBefore(today)) {
        firstOpen++;
      }
      var spent = 0.0;
      // Past days, replayed one at a time with what was known on the day.
      for (var i = 0; i < firstOpen; i++) {
        final fixed = known[i].fixedKcal(t);
        if (fixed != null) {
          kcal[i] = fixed;
        } else {
          final view = [...known.sublist(0, i + 1), ...planned.sublist(i + 1)];
          final share = _eatingShare(t, spent, view, i);
          kcal[i] = share.kcal;
          capped[i] = share.capped;
          floored[i] = share.floored;
        }
        spent += kcal[i];
      }
      // Today and later share what is left, with everything logged so far.
      if (firstOpen < 7) {
        final share = _eatingShare(t, spent, known, firstOpen);
        for (var i = firstOpen; i < 7; i++) {
          final fixed = known[i].fixedKcal(t);
          if (fixed != null) {
            kcal[i] = fixed;
          } else {
            kcal[i] = share.kcal;
            capped[i] = share.capped;
            floored[i] = share.floored;
          }
        }
      }
    }

    final planProtein = eatingMacros?.call(t).proteinG;
    return [
      for (var i = 0; i < 7; i++)
        DayTarget(
          day: weekDays[i],
          kcal: kcal[i],
          fastDayType: known[i].fastType,
          isPast: weekDays[i].isBefore(today),
          capped: capped[i],
          floored: floored[i],
          macros: eatingMacros == null
              ? null
              : _macrosFor(
                  known[i].fastType,
                  kcal[i],
                  planProtein!,
                  eatingMacros,
                ),
        ),
    ];
  }

  /// The per-eating-day share of what is left of the week's budget for the
  /// days from [from] on, clamped to `[T, cap]`.
  static _Share _eatingShare(
    double t,
    double spent,
    List<_DayKind> view,
    int from,
  ) {
    var remaining = 7 * t - spent;
    var eatingDays = 0;
    for (var j = from; j < 7; j++) {
      final fixed = view[j].fixedKcal(t);
      if (fixed != null) {
        remaining -= fixed;
      } else {
        eatingDays++;
      }
    }
    if (eatingDays == 0) return _Share(t);
    final raw = remaining / eatingDays;
    final cap = t * kRebankEatingCapFactor;
    if (raw > cap) return _Share(cap, capped: true);
    if (raw < t) return _Share(t, floored: true);
    return _Share(raw);
  }

  static DayMacros _macrosFor(
    FastDayType? type,
    double kcal,
    double planProtein,
    DayMacros Function(double kcal) eatingMacros,
  ) {
    switch (type) {
      case null:
      case FastDayType.timeRestricted:
        return eatingMacros(kcal);
      case FastDayType.water:
        return DayMacros.zero;
      case FastDayType.modified:
        final protein = min(
          planProtein,
          kModifiedFastDayProteinShare * kcal / 4,
        );
        final fat = kcal * kModifiedFastDayFatShare / 9;
        final carbs = max(0.0, (kcal - protein * 4 - fat * 9) / 4);
        return DayMacros(proteinG: protein, fatG: fat, carbsG: carbs);
    }
  }

  static _DayKind _dayKind(ResolvedFastDay? fd) => fd == null || !fd.isFasting
      ? const _DayKind(null, null)
      : _DayKind(fd.type, fd.kcal);

  // ── Pace (§5.3) ────────────────────────────────────────────────────────

  /// The planned pace including fast days (spec §5.3). In `extra` mode on a
  /// `lose` plan each planned fast day of a week adds `T − k` kcal of
  /// deficit: `plannedRate + Σ(T − k) / 7700`. Any other mode or direction
  /// (fast days re-bank) returns [plannedRateKg] unchanged.
  static double effectiveWeeklyRate({
    required double plannedRateKg,
    required String goalDirection,
    required FastingSchedule? schedule,
    required FastingCalorieMode mode,
    required double baseKcal,
  }) {
    if (goalDirection != 'lose' ||
        mode != FastingCalorieMode.extra ||
        schedule == null ||
        !schedule.hasFastDays) {
      return plannedRateKg;
    }
    final k = schedule.plannedFastDayKcal;
    final perDay = k == null ? 0.0 : max(0.0, baseKcal - k);
    return plannedRateKg +
        schedule.fastDaysPerWeek * perDay / kKcalPerKgBodyweight;
  }

  /// The `extra`-mode deficit `Σ(T − k)` of the plan week starting at
  /// [weekStart], counting the days as logged: a broken or skipped day adds
  /// nothing, an unplanned fast day logged done adds its deficit, and a
  /// planned day with no row counts as fasted (spec §5.3 "past logs count").
  static double weekExtraDeficitKcal({
    required DateTime weekStart,
    required double baseKcal,
    required FastingSchedule? schedule,
    required List<FastDayLog> days,
  }) {
    final index = _DayIndex(days);
    final start = fastingWeekStartOf(weekStart);
    var sum = 0.0;
    for (var i = 0; i < 7; i++) {
      final fd = index.resolve(fastingAddDays(start, i), schedule);
      final k = fd?.kcal;
      if (fd == null || !fd.isFasting || k == null) continue;
      sum += max(0.0, baseKcal - k);
    }
    return sum;
  }

  // ── Weigh-ins (§5.2) ───────────────────────────────────────────────────

  /// Whether the weigh-in at [at] is fasted (spec §5.2). [fastedOverride]
  /// (`bodyweight_entries.fastedOverride`) wins when set.
  static bool isFastedWeighIn(
    DateTime at,
    List<FastSpan> spans,
    List<FastDayLog> days,
    FastingSchedule? schedule, {
    bool? fastedOverride,
  }) => checkWeighIn(
    at,
    spans,
    days,
    schedule,
    fastedOverride: fastedOverride,
  ).fasted;

  /// The §5.2 rule with its reason, for the coach line and the log row. A
  /// weigh-in is fasted when:
  /// - a timed fast of [kFastedWeighInMinHours] or more was running at it,
  ///   or ended no more than [kFastedWeighInAfterHours] before it;
  /// - it is on a `modified` or `water` fast day, or before 12:00 on the
  ///   morning after one;
  /// - it is on a time-restricted day, from 12:00.
  ///
  /// Broken and skipped days are not fast days. A planned day with no row
  /// is.
  static FastedWeighInCheck checkWeighIn(
    DateTime at,
    List<FastSpan> spans,
    List<FastDayLog> days,
    FastingSchedule? schedule, {
    bool? fastedOverride,
  }) {
    if (fastedOverride != null) {
      return FastedWeighInCheck(
        fasted: fastedOverride,
        reason: fastedOverride ? FastedWeighInReason.override : null,
        overridden: true,
      );
    }

    final minFast = Duration(minutes: (kFastedWeighInMinHours * 60).round());
    final after = Duration(minutes: (kFastedWeighInAfterHours * 60).round());
    Duration? longest;
    for (final s in spans) {
      if (s.startedAt.isAfter(at)) continue;
      final end = s.endedAt;
      final Duration length;
      if (end == null || end.isAfter(at)) {
        length = at.difference(s.startedAt); // running at the weigh-in
      } else if (at.difference(end) <= after) {
        length = s.durationAt(at); // ended shortly before
      } else {
        continue;
      }
      if (length >= minFast && (longest == null || length > longest)) {
        longest = length;
      }
    }
    if (longest != null) {
      return FastedWeighInCheck(
        fasted: true,
        reason: FastedWeighInReason.timedFast,
        fastLength: longest,
      );
    }

    final index = _DayIndex(days);
    final day = fastingDateOnly(at);
    final morning = at.hour < kFastedWeighInNoonHour;
    final fd = index.resolve(day, schedule);
    if (fd != null && fd.isFasting) {
      if (fd.type.reducesCalories) {
        return const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.fastDay,
        );
      }
      if (!morning) {
        return const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.timeRestrictedDay,
        );
      }
    }
    if (morning) {
      final prev = index.resolve(fastingAddDays(day, -1), schedule);
      if (prev != null && prev.isFasting && prev.type.reducesCalories) {
        return const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.morningAfterFastDay,
        );
      }
    }
    return FastedWeighInCheck.notFasted;
  }

  // ── Training (§5.4) ────────────────────────────────────────────────────

  /// Minutes into the timed fast running at [time], or null when none was
  /// running. Saved as `workout_sessions.fastedMinutes` with the session's
  /// start time.
  static int? fastedMinutesAt(DateTime time, List<FastSpan> spans) {
    FastSpan? running;
    for (final s in spans) {
      if (s.startedAt.isAfter(time)) continue;
      final end = s.endedAt;
      if (end != null && !end.isAfter(time)) continue;
      if (running == null || s.startedAt.isAfter(running.startedAt)) {
        running = s;
      }
    }
    return running == null
        ? null
        : time.difference(running.startedAt).inMinutes;
  }

  /// The fasting context of a session starting at [time]: the running fast
  /// and/or the fast day, for the Ready stage's "Fasted 16 h" / "Fast day".
  static TrainingFastContext trainingContextAt(
    DateTime time,
    List<FastSpan> spans,
    List<FastDayLog> days,
    FastingSchedule? schedule,
  ) {
    final fd = resolveFastDay(time, schedule, days);
    return TrainingFastContext(
      fastedMinutes: fastedMinutesAt(time, spans),
      fastDayType: fd != null && fd.isFasting ? fd.type : null,
    );
  }

  /// Fasted vs fed (spec §5.4): for each template with at least
  /// [kFastedVsFedMinFastedSessions] fasted and [kFastedVsFedMinFedSessions]
  /// fed sessions in the last [kFastedVsFedWindowDays] days, the ratio of
  /// average volume; the ratios are averaged.
  static FastedVsFed fastedVsFed(
    List<SessionVolumeSample> sessions,
    DateTime now,
  ) {
    final from = DateTime(
      now.year,
      now.month,
      now.day - kFastedVsFedWindowDays,
      now.hour,
      now.minute,
      now.second,
    );
    final byTemplate = <int, List<SessionVolumeSample>>{};
    var fastedSessions = 0;
    for (final s in sessions) {
      if (s.date.isBefore(from) || s.date.isAfter(now)) continue;
      byTemplate.putIfAbsent(s.templateId, () => []).add(s);
      if (s.isFasted) fastedSessions++;
    }
    final ratios = <double>[];
    for (final list in byTemplate.values) {
      final fasted = [
        for (final s in list)
          if (s.isFasted) s.volume,
      ];
      final fed = [
        for (final s in list)
          if (!s.isFasted) s.volume,
      ];
      if (fasted.length < kFastedVsFedMinFastedSessions ||
          fed.length < kFastedVsFedMinFedSessions) {
        continue;
      }
      final fedAvg = fed.reduce((a, b) => a + b) / fed.length;
      if (fedAvg <= 0) continue;
      final fastedAvg = fasted.reduce((a, b) => a + b) / fasted.length;
      ratios.add(fastedAvg / fedAvg);
    }
    return FastedVsFed(
      fastedSessions: fastedSessions,
      comparedTemplates: ratios.length,
      volumeChange: ratios.isEmpty
          ? null
          : ratios.reduce((a, b) => a + b) / ratios.length - 1,
    );
  }
}

/// Fast-day logs by calendar day.
class _DayIndex {
  final Map<DateTime, FastDayLog> _byDay;

  const _DayIndex.empty() : _byDay = const {};

  factory _DayIndex(List<FastDayLog> days) {
    if (days.isEmpty) return const _DayIndex.empty();
    return _DayIndex._({for (final d in days) fastingDateOnly(d.day): d});
  }

  const _DayIndex._(this._byDay);

  ResolvedFastDay? resolve(DateTime day, FastingSchedule? schedule) {
    final date = fastingDateOnly(day);
    final planned = schedule != null && schedule.isPlannedFastDay(date);
    final log = _byDay[date];
    if (log != null) {
      return ResolvedFastDay(
        day: date,
        type: log.type,
        kcal: log.type.kcalFor(log.kcalTarget),
        planned: planned,
        log: log,
      );
    }
    if (!planned) return null;
    return ResolvedFastDay(
      day: date,
      type: schedule.plannedFastDayType,
      kcal: schedule.plannedFastDayKcal,
      planned: true,
    );
  }
}

/// A day as the calorie maths sees it: an eating day ([fastType] null) or a
/// fast day with its own target.
class _DayKind {
  final FastDayType? fastType;
  final int? kcal;

  const _DayKind(this.fastType, this.kcal);

  /// The day's fixed kcal, or null for an eating day that takes a share.
  double? fixedKcal(double t) {
    if (fastType == null) return null;
    return (kcal ?? t).toDouble();
  }
}

class _Share {
  final double kcal;
  final bool capped;
  final bool floored;

  const _Share(this.kcal, {this.capped = false, this.floored = false});
}
