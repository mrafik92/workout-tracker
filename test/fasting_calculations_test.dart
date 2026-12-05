import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/utils/fasting_calculations.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';

// Fixed dates only. 2026-03-02 is a Monday.
final _mon = DateTime(2026, 3, 2);
DateTime _d(int dayOffset, [int hour = 0, int minute = 0]) =>
    DateTime(_mon.year, _mon.month, _mon.day + dayOffset, hour, minute);

const int _monBit = 1 << 0;
const int _thuBit = 1 << 3;
const int _satBit = 1 << 5;
const int _sunBit = 1 << 6;

var _nextId = 1;

FastSpan _fast(
  DateTime start,
  Duration length, {
  int targetHours = 16,
  bool open = false,
}) => FastSpan(
  id: _nextId++,
  startedAt: start,
  endedAt: open ? null : start.add(length),
  targetMinutes: targetHours * 60,
  protocol: FastingProtocol.sixteenEight,
);

FastDayLog _log(
  DateTime day,
  FastDayStatus status, {
  FastDayType type = FastDayType.modified,
  int kcal = 500,
}) => FastDayLog(
  id: _nextId++,
  day: day,
  type: type,
  kcalTarget: kcal,
  status: status,
);

FastingSchedule _fastDays(
  int mask, {
  FastDayType type = FastDayType.modified,
  int kcal = 500,
  FastingProtocol? protocol,
  int? startMinute,
  DateTime? since,
  FastingCalorieMode mode = FastingCalorieMode.rebank,
}) => FastingSchedule(
  protocol: protocol,
  startMinuteOfDay: startMinute,
  fastDaysMask: mask,
  fastDayType: type,
  fastDayKcal: kcal,
  since: since,
  calorieMode: mode,
);

const _timed168 = FastingSchedule(
  protocol: FastingProtocol.sixteenEight,
  startMinuteOfDay: 20 * 60,
);

List<double> _kcals(List<DayTarget> t) => [for (final d in t) d.kcal];

void main() {
  group('models', () {
    test('db values round-trip', () {
      for (final p in FastingProtocol.values) {
        expect(FastingProtocol.fromDb(p.dbValue), p);
      }
      expect(FastingProtocol.fromDb(null), isNull);
      expect(FastingProtocol.fromDb('48h'), FastingProtocol.custom);
      for (final t in FastDayType.values) {
        expect(FastDayType.fromDb(t.dbValue), t);
      }
      for (final s in FastDayStatus.values) {
        expect(FastDayStatus.fromDb(s.dbValue), s);
      }
      expect(FastingCalorieMode.fromDb(null), FastingCalorieMode.rebank);
      expect(FastingCalorieMode.fromDb('extra'), FastingCalorieMode.extra);
    });

    test('fast-day mask uses bit 0 = Monday and honours since', () {
      final s = _fastDays(_monBit | _thuBit, since: _d(1, 9));
      expect(s.fastDaysPerWeek, 2);
      expect(s.isPlannedFastDay(_d(0)), isFalse, reason: 'before since');
      expect(s.isPlannedFastDay(_d(3)), isTrue);
      expect(s.isPlannedFastDay(_d(7)), isTrue);
      expect(s.isPlannedFastDay(_d(8)), isFalse);
      expect(s.isFastDayOnly, isTrue);
      expect(_timed168.isFastDayOnly, isFalse);
      expect(const FastingSchedule().isActive, isFalse);
    });

    test('fast-day kcal by type', () {
      expect(FastDayType.water.kcalFor(500), 0);
      expect(FastDayType.modified.kcalFor(null), 500);
      expect(FastDayType.timeRestricted.kcalFor(500), isNull);
    });
  });

  group('currentState', () {
    test('off without a schedule or a running fast', () {
      expect(
        FastingCalculations.currentState(null, const [], const [], _d(0, 9)),
        isA<FastingOff>(),
      );
      expect(
        FastingCalculations.currentState(
          const FastingSchedule(),
          const [],
          const [],
          _d(0, 9),
        ),
        isA<FastingOff>(),
      );
    });

    test('a running fast reports elapsed, target and end', () {
      final span = _fast(_d(0, 20), Duration.zero, open: true);
      final now = _d(1, 10, 20);
      final state =
          FastingCalculations.currentState(_timed168, [span], const [], now)
              as FastingActive;
      expect(state.span, same(span));
      expect(state.elapsed, const Duration(hours: 14, minutes: 20));
      expect(state.target, const Duration(hours: 16));
      expect(state.endsAt, _d(1, 12));
      expect(state.reachedTarget, isFalse);

      final later =
          FastingCalculations.currentState(
                _timed168,
                [span],
                const [],
                _d(1, 12, 5),
              )
              as FastingActive;
      expect(later.reachedTarget, isTrue);
      expect(later.progress, 1);
    });

    test('a running fast wins over a fast day, even with no schedule', () {
      final span = _fast(_d(0, 6), Duration.zero, open: true);
      final state = FastingCalculations.currentState(
        _fastDays(_monBit),
        [span],
        const [],
        _d(0, 9),
      );
      expect(state, isA<FastingActive>());
      expect(
        FastingCalculations.currentState(null, [span], const [], _d(0, 9)),
        isA<FastingActive>(),
      );
    });

    test('a planned fast day with no row is a fast day', () {
      final state =
          FastingCalculations.currentState(
                _fastDays(_monBit | _thuBit),
                const [],
                const [],
                _d(3, 9),
              )
              as FastingFastDay;
      expect(state.type, FastDayType.modified);
      expect(state.kcal, 500);
      expect(state.log, isNull);
    });

    test('a broken fast day is an eating day with the next fast', () {
      final state =
          FastingCalculations.currentState(
                _fastDays(_monBit | _thuBit),
                const [],
                [_log(_d(0), FastDayStatus.broken)],
                _d(0, 15),
              )
              as FastingEating;
      expect(state.nextFastAt, _d(3));
    });

    test('an unplanned fast day logged done is a fast day', () {
      final state =
          FastingCalculations.currentState(_timed168, const [], [
                _log(
                  _d(1),
                  FastDayStatus.done,
                  type: FastDayType.water,
                  kcal: 0,
                ),
              ], _d(1, 9))
              as FastingFastDay;
      expect(state.type, FastDayType.water);
      expect(state.kcal, 0);
    });

    test('eating: next fast at the usual start, today or tomorrow', () {
      final morning =
          FastingCalculations.currentState(
                _timed168,
                [_fast(_d(-1, 20), const Duration(hours: 16))],
                const [],
                _d(0, 13),
              )
              as FastingEating;
      expect(morning.nextFastAt, _d(0, 20));

      final night =
          FastingCalculations.currentState(
                _timed168,
                const [],
                const [],
                _d(0, 21),
              )
              as FastingEating;
      expect(night.nextFastAt, _d(1, 20));
    });

    test('eating: the sooner of the timed start and the next fast day', () {
      final s = _fastDays(
        _thuBit,
        protocol: FastingProtocol.sixteenEight,
        startMinute: 20 * 60,
      );
      final wed =
          FastingCalculations.currentState(s, const [], const [], _d(2, 21))
              as FastingEating;
      expect(wed.nextFastAt, _d(3), reason: 'Thu midnight before Thu 20:00');
      final mon =
          FastingCalculations.currentState(s, const [], const [], _d(0, 9))
              as FastingEating;
      expect(mon.nextFastAt, _d(0, 20));
    });
  });

  group('streak', () {
    // Daily 16:8, 20:00 to 12:00 the next day: each fast counts on the day it
    // ended.
    List<FastSpan> daily(int fromDay, int toDayExclusive) => [
      for (var i = fromDay; i < toDayExclusive; i++)
        _fast(_d(i, 20), const Duration(hours: 16)),
    ];

    int days(FastingStreak s) => (s as FastingDayStreak).days;

    test('today does not break the streak until it is over', () {
      // Fasts end Tue, Wed, Thu at 12:00; it is Fri 10:00 with none yet.
      final spans = daily(0, 3);
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, _d(4, 10))),
        3,
      );
      // Friday's fast (Thu 20:00 → Fri 12:00) is done by 13:00.
      final withToday = daily(0, 4);
      expect(
        days(
          FastingCalculations.streak(withToday, const [], _timed168, _d(4, 13)),
        ),
        4,
      );
      // A running fast is not counted yet.
      expect(
        days(
          FastingCalculations.streak(withToday, const [], _timed168, _d(4, 11)),
        ),
        3,
      );
    });

    test('a fast counts on the day it ended, across midnight', () {
      // One fast, Mon 20:00 → Tue 12:00: Tuesday, not Monday.
      final spans = daily(0, 1);
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, _d(1, 23))),
        1,
      );
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, _d(2, 23))),
        1,
        reason: 'Wednesday is not over, Tuesday still counts',
      );
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, _d(3, 9))),
        0,
        reason: 'Wednesday passed without a fast',
      );
    });

    test('a fast short of its target, or a missed day, breaks it', () {
      final spans = [
        _fast(_d(0, 20), const Duration(hours: 16)), // ends Tue
        _fast(_d(1, 20), const Duration(hours: 15)), // ends Wed, short
        _fast(_d(2, 20), const Duration(hours: 16)), // ends Thu
        _fast(_d(3, 20), const Duration(hours: 16)), // ends Fri
      ];
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, _d(4, 13))),
        2,
      );
    });

    test('counts calendar days across DST changes', () {
      // Two months of daily fasts covering the US (8 Mar), EU (29 Mar) and
      // Egypt (24 Apr) 2026 clock changes, whatever zone the tests run in.
      final start = DateTime(2026, 3, 1, 20);
      final spans = [
        for (var i = 0; i < 61; i++)
          FastSpan(
            id: i,
            startedAt: DateTime(start.year, start.month, start.day + i, 20),
            endedAt: DateTime(start.year, start.month, start.day + i + 1, 12),
            targetMinutes: 15 * 60,
            protocol: FastingProtocol.sixteenEight,
          ),
      ];
      // The last fast ends 1 May 12:00.
      final now = DateTime(2026, 5, 1, 18);
      expect(
        days(FastingCalculations.streak(spans, const [], _timed168, now)),
        61,
      );
      // Remove the fast ending 30 Mar (the day after the EU change).
      final gap = [
        for (final s in spans)
          if (s.endedAt != DateTime(2026, 3, 30, 12)) s,
      ];
      expect(
        days(FastingCalculations.streak(gap, const [], _timed168, now)),
        32,
        reason: '31 Mar to 1 May',
      );
    });

    test('a done fast day keeps a combined schedule streak going', () {
      final s = _fastDays(
        _thuBit,
        type: FastDayType.water,
        kcal: 0,
        protocol: FastingProtocol.sixteenEight,
      );
      // Fasts end Tue, Wed and Fri; Thursday is a planned water day with no
      // row, which counts as done once it has passed.
      final spans = [
        _fast(_d(0, 20), const Duration(hours: 16)),
        _fast(_d(1, 20), const Duration(hours: 16)),
        _fast(_d(3, 20), const Duration(hours: 16)),
      ];
      expect(
        days(FastingCalculations.streak(spans, const [], s, _d(4, 13))),
        4,
      );
      // Logged broken: the streak restarts on Friday.
      expect(
        days(
          FastingCalculations.streak(
            spans,
            [_log(_d(3), FastDayStatus.broken, type: FastDayType.water)],
            s,
            _d(4, 13),
          ),
        ),
        1,
      );
    });

    test('fast-day-only schedules use weekly adherence', () {
      final s = _fastDays(_monBit | _thuBit);
      FastingWeeklyAdherence at(
        DateTime now, [
        List<FastDayLog> logs = const [],
      ]) =>
          FastingCalculations.streak(const [], logs, s, now)
              as FastingWeeklyAdherence;

      // Friday: both planned days passed with no row, so both count (§10.1).
      var a = at(_d(4, 9));
      expect((a.done, a.planned), (2, 2));
      // Tuesday: Monday done, Thursday still to come.
      a = at(_d(1, 9));
      expect((a.done, a.planned), (1, 2));
      // Thursday itself counts once it is logged done, or once it is over.
      a = at(_d(3, 9));
      expect((a.done, a.planned), (1, 2));
      a = at(_d(3, 9), [_log(_d(3), FastDayStatus.done)]);
      expect((a.done, a.planned), (2, 2));
      // A broken day does not count.
      a = at(_d(4, 9), [_log(_d(0), FastDayStatus.broken)]);
      expect((a.done, a.planned), (1, 2));
      // An unplanned day logged done is added to both.
      a = at(_d(4, 9), [_log(_d(2), FastDayStatus.done)]);
      expect((a.done, a.planned), (3, 3));
      // Next week starts again; its Monday is today and not logged yet.
      a = at(_d(7, 9));
      expect((a.done, a.planned), (0, 2));
    });
  });

  group('stats', () {
    test('empty', () {
      final s = FastingCalculations.stats(const [], _d(0));
      expect(s.longest, isNull);
      expect(s.average, isNull);
      expect(s.completionRate, isNull);
      expect(s.count, 0);
    });

    test('longest ever, average and completion over 30 days', () {
      final now = _d(40, 12);
      final spans = [
        _fast(_d(0, 20), const Duration(hours: 36), targetHours: 36), // old
        _fast(_d(30, 20), const Duration(hours: 16)),
        _fast(_d(31, 20), const Duration(hours: 18)),
        _fast(_d(32, 20), const Duration(hours: 14)), // short
        _fast(_d(40, 8), Duration.zero, open: true), // running, ignored
      ];
      final s = FastingCalculations.stats(spans, now);
      expect(s.longest, const Duration(hours: 36));
      expect(s.count, 3);
      expect(s.average, const Duration(hours: 16));
      expect(s.completionRate, closeTo(2 / 3, 1e-9));
    });
  });

  group('weekMarks', () {
    test('a fast that crosses the week boundary fills the new Monday', () {
      // Sun 20:00 → Mon 12:00 (next week).
      final spans = [_fast(_d(6, 20), const Duration(hours: 16))];
      final now = _d(8, 9);
      final thisWeek = FastingCalculations.weekMarks(
        _d(7),
        spans,
        const [],
        _timed168,
        now,
      );
      final lastWeek = FastingCalculations.weekMarks(
        _d(0),
        spans,
        const [],
        _timed168,
        now,
      );
      expect(thisWeek.first.day, _d(7));
      expect(thisWeek.first.success, isTrue);
      expect(thisWeek.first.longestFast, same(spans.single));
      expect(lastWeek.last.day, _d(6));
      expect(lastWeek.last.success, isFalse);
      expect(thisWeek[2].isFuture, isTrue);
      // The fast is also the running fast at Monday 9:00 of the new week.
      expect(FastingCalculations.fastedMinutesAt(_d(7, 9), spans), 13 * 60);
    });

    test('fast days fill once passed or logged done', () {
      final s = _fastDays(_monBit | _thuBit);
      final marks = FastingCalculations.weekMarks(
        _d(2),
        const [],
        [_log(_d(0), FastDayStatus.broken)],
        s,
        _d(3, 9),
      );
      expect(marks[0].success, isFalse, reason: 'broken');
      expect(marks[0].fastDay!.status, FastDayStatus.broken);
      expect(marks[3].success, isFalse, reason: 'today, not logged yet');
      expect(marks[3].fastDay!.planned, isTrue);
    });
  });

  group('dayTargets (§5.1)', () {
    const t = 2000.0;
    List<DayTarget> targets({
      required FastingSchedule schedule,
      required DateTime now,
      List<FastDayLog> logs = const [],
      FastingCalorieMode mode = FastingCalorieMode.rebank,
      String goal = 'lose',
      DayMacros Function(double)? macros,
      DateTime? weekStart,
    }) => FastingCalculations.dayTargets(
      weekStart: weekStart ?? _mon,
      baseKcal: t,
      schedule: schedule,
      days: logs,
      mode: mode,
      goalDirection: goal,
      now: now,
      eatingMacros: macros,
    );

    test('worked example: Mon and Thu at 500 give 2,600 eating days', () {
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(0, 8),
      );
      expect(_kcals(week), [500, 2600, 2600, 500, 2600, 2600, 2600]);
      expect(week.fold<double>(0, (s, d) => s + d.kcal), 7 * t);
      expect(week.every((d) => !d.capped && !d.floored), isTrue);
      expect(week[0].fastDayType, FastDayType.modified);
      expect(week[1].isFastDay, isFalse);
      expect(week[0].day, _d(0));
      expect(week[6].day, _d(6));
    });

    test('eating days are capped at 1.35 T (2,700)', () {
      final week = targets(
        schedule: _fastDays(
          _monBit | _thuBit | _satBit,
          type: FastDayType.water,
          kcal: 0,
        ),
        now: _d(0, 8),
      );
      // 14,000 over four eating days would be 3,500.
      expect(_kcals(week), [0, 2700, 2700, 0, 2700, 0, 2700]);
      expect(week[1].capped, isTrue);
      expect(week[0].capped, isFalse);
    });

    test('weekStart is normalised to its Monday', () {
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(0, 8),
        weekStart: _d(3, 15),
      );
      expect(week.first.day, _d(0));
    });

    test('midweek: a broken day takes calories from later days only', () {
      // It is Friday; Thursday's fast was broken.
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(4, 9),
        logs: [_log(_d(3), FastDayStatus.broken)],
      );
      // Mon to Wed are fixed at what they were; Thu to Sun share what is left
      // (14,000 − 500 − 2 × 2,600 = 8,300 over four days).
      expect(_kcals(week), [500, 2600, 2600, 2075, 2075, 2075, 2075]);
      expect(week.take(4).every((d) => d.isPast), isTrue);
      expect(week[4].isPast, isFalse);
      expect(week[3].isFastDay, isFalse);
      expect(week.fold<double>(0, (s, d) => s + d.kcal), 7 * t);
    });

    test('midweek: a day logged broken today rebalances from today', () {
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(3, 13),
        logs: [_log(_d(3), FastDayStatus.broken)],
      );
      expect(_kcals(week), [500, 2600, 2600, 2075, 2075, 2075, 2075]);
    });

    test('an eating day never goes below T; the week ends over budget', () {
      // Sat and Sun planned: Mon to Fri get 2,600. Saturday is skipped, and
      // only 500 kcal of the week is left for it.
      final week = targets(
        schedule: _fastDays(_satBit | _sunBit),
        now: _d(5, 14),
        logs: [_log(_d(5), FastDayStatus.skipped)],
      );
      expect(_kcals(week), [2600, 2600, 2600, 2600, 2600, 2000, 500]);
      expect(week[5].floored, isTrue);
      expect(week.fold<double>(0, (s, d) => s + d.kcal), greaterThan(7 * t));
    });

    test('a planned fast day with no row counts as done once passed', () {
      // Friday, no logs at all: Monday and Thursday stay fast days.
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(4, 9),
      );
      expect(_kcals(week), [500, 2600, 2600, 500, 2600, 2600, 2600]);
    });

    test('an unplanned fast day logged done re-banks into later days', () {
      final week = targets(
        schedule: _fastDays(_monBit),
        now: _d(2, 9),
        logs: [_log(_d(2), FastDayStatus.done)],
      );
      // Mon 500, Tue 2,250 (six eating days then), Wed 500, and
      // 14,000 − 3,250 = 10,750 over Thu to Sun → 2,687.5.
      expect(_kcals(week), [500, 2250, 500, 2687.5, 2687.5, 2687.5, 2687.5]);
    });

    test('time-restricted days get T and leave the rest alone', () {
      final week = targets(
        schedule: _fastDays(
          _monBit | _thuBit,
          type: FastDayType.timeRestricted,
        ),
        now: _d(0, 8),
      );
      expect(_kcals(week), List.filled(7, 2000.0));
      expect(week[0].fastDayType, FastDayType.timeRestricted);
    });

    test('planned days before the schedule took effect do not exist', () {
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit, since: _d(2)),
        now: _d(4, 9),
      );
      // Monday is before the schedule: an eating day. Thursday is planned.
      expect(week[0].isFastDay, isFalse);
      expect(week[3].isFastDay, isTrue);
      expect(_kcals(week), [2250, 2250, 2250, 500, 2250, 2250, 2250]);
    });

    test('extra mode: eating days stay at T on a lose plan', () {
      final week = targets(
        schedule: _fastDays(_monBit | _thuBit),
        now: _d(0, 8),
        mode: FastingCalorieMode.extra,
      );
      expect(_kcals(week), [500, 2000, 2000, 500, 2000, 2000, 2000]);
    });

    test('extra mode is ignored for build and maintain plans', () {
      for (final goal in ['build', 'maintain']) {
        final week = targets(
          schedule: _fastDays(_monBit | _thuBit),
          now: _d(0, 8),
          mode: FastingCalorieMode.extra,
          goal: goal,
        );
        expect(_kcals(week), [
          500,
          2600,
          2600,
          500,
          2600,
          2600,
          2600,
        ], reason: goal);
      }
    });

    test('macros: eating days use the plan rule, fast days protein first', () {
      final seen = <double>[];
      DayMacros plan(double kcal) {
        seen.add(kcal);
        return DayMacros(
          proteinG: 150,
          fatG: kcal * 0.28 / 9,
          carbsG: (kcal - 600 - kcal * 0.28) / 4,
        );
      }

      final week = targets(
        schedule: _fastDays(_monBit),
        now: _d(0, 8),
        logs: [
          _log(_d(3), FastDayStatus.done, type: FastDayType.water, kcal: 0),
        ],
        macros: plan,
      );
      final mon = week[0].macros!;
      expect(mon.proteinG, 75, reason: 'min(150, 0.6 × 500 / 4)');
      expect(mon.fatG, closeTo(500 * 0.25 / 9, 1e-9));
      expect(mon.carbsG, closeTo((500 - 300 - 125) / 4, 1e-9));
      expect(week[3].macros, same(DayMacros.zero));
      expect(week[1].macros!.proteinG, 150);
      expect(seen, contains(t), reason: 'plan protein comes from T');
      expect(seen, contains(week[1].kcal));

      // A small modified day is capped by the plan's protein.
      final big = targets(
        schedule: _fastDays(_monBit, kcal: 800),
        now: _d(0, 8),
        macros: (k) => const DayMacros(proteinG: 100, fatG: 0, carbsG: 0),
      );
      expect(big[0].macros!.proteinG, 100);

      // Without a macro rule there are no macros.
      expect(
        targets(schedule: _fastDays(_monBit), now: _d(0, 8))[0].macros,
        isNull,
      );
    });
  });

  group('effectiveWeeklyRate (§5.3)', () {
    test(
      'worked example: 0.5 kg/wk plus two 500 kcal days is ~0.89 → warn',
      () {
        final rate = FastingCalculations.effectiveWeeklyRate(
          plannedRateKg: 0.5,
          goalDirection: 'lose',
          schedule: _fastDays(_monBit | _thuBit),
          mode: FastingCalorieMode.extra,
          baseKcal: 2000,
        );
        expect(rate, closeTo(0.5 + 3000 / 7700, 1e-9));
        expect(rate, closeTo(0.89, 0.005));
        expect(WeightGoalCalculations.paceWarningFor('lose', rate), 'warn');
      },
    );

    test('rebank, build and maintain keep the planned pace', () {
      double rate(FastingCalorieMode mode, String goal) =>
          FastingCalculations.effectiveWeeklyRate(
            plannedRateKg: 0.5,
            goalDirection: goal,
            schedule: _fastDays(_monBit | _thuBit),
            mode: mode,
            baseKcal: 2000,
          );
      expect(rate(FastingCalorieMode.rebank, 'lose'), 0.5);
      expect(rate(FastingCalorieMode.extra, 'build'), 0.5);
      expect(rate(FastingCalorieMode.extra, 'maintain'), 0.5);
    });

    test('time-restricted days add no deficit; water days add T', () {
      double rate(FastDayType type) => FastingCalculations.effectiveWeeklyRate(
        plannedRateKg: 0.5,
        goalDirection: 'lose',
        schedule: _fastDays(_monBit, type: type),
        mode: FastingCalorieMode.extra,
        baseKcal: 2000,
      );
      expect(rate(FastDayType.timeRestricted), 0.5);
      expect(rate(FastDayType.water), closeTo(0.5 + 2000 / 7700, 1e-9));
    });

    test('a logged week counts only the days that were fasted', () {
      final s = _fastDays(_monBit | _thuBit);
      double deficit(List<FastDayLog> logs) =>
          FastingCalculations.weekExtraDeficitKcal(
            weekStart: _mon,
            baseKcal: 2000,
            schedule: s,
            days: logs,
          );
      expect(deficit(const []), 3000);
      expect(deficit([_log(_d(3), FastDayStatus.broken)]), 1500);
      expect(
        deficit([
          _log(_d(5), FastDayStatus.done, type: FastDayType.water, kcal: 0),
        ]),
        5000,
      );
    });
  });

  group('weigh-ins (§5.2)', () {
    bool fasted(
      DateTime at, {
      List<FastSpan> spans = const [],
      List<FastDayLog> logs = const [],
      FastingSchedule? schedule,
      bool? override,
    }) => FastingCalculations.isFastedWeighIn(
      at,
      spans,
      logs,
      schedule,
      fastedOverride: override,
    );

    test('a 16:8 morning weigh-in is not fasted', () {
      final spans = [_fast(_d(0, 20), Duration.zero, open: true)];
      expect(fasted(_d(1, 7), spans: spans, schedule: _timed168), isFalse);
      // Nor after a finished 16 h fast.
      final done = [_fast(_d(0, 20), const Duration(hours: 16))];
      expect(fasted(_d(1, 13), spans: done, schedule: _timed168), isFalse);
    });

    test('a timed fast of 20 h or more running at the weigh-in', () {
      final spans = [
        _fast(_d(0, 9), Duration.zero, open: true, targetHours: 24),
      ];
      final check = FastingCalculations.checkWeighIn(
        _d(1, 7),
        spans,
        const [],
        null,
      );
      expect(check.fasted, isTrue);
      expect(check.reason, FastedWeighInReason.timedFast);
      expect(check.fastLength, const Duration(hours: 22));
      // 19 h in, not yet.
      expect(fasted(_d(1, 4), spans: spans), isFalse);
      // The fast started after the weigh-in.
      expect(fasted(_d(0, 8), spans: spans), isFalse);
    });

    test('a 20 h+ fast that ended no more than 12 h before', () {
      final spans = [
        _fast(_d(0, 8), const Duration(hours: 24), targetHours: 24),
      ]; // ends Tue 08:00
      expect(fasted(_d(1, 20), spans: spans), isTrue);
      expect(fasted(_d(1, 20, 1), spans: spans), isFalse);
      final check = FastingCalculations.checkWeighIn(
        _d(1, 9),
        spans,
        const [],
        null,
      );
      expect(check.fastLength, const Duration(hours: 24));
    });

    test('on a modified or water fast day, or the morning after', () {
      final s = _fastDays(_monBit);
      expect(fasted(_d(0, 7), schedule: s), isTrue);
      expect(fasted(_d(0, 21), schedule: s), isTrue);
      final morningAfter = FastingCalculations.checkWeighIn(
        _d(1, 7),
        const [],
        const [],
        s,
      );
      expect(morningAfter.reason, FastedWeighInReason.morningAfterFastDay);
      expect(fasted(_d(1, 12), schedule: s), isFalse);
      // Water day logged without a schedule.
      final water = [
        _log(_d(2), FastDayStatus.done, type: FastDayType.water, kcal: 0),
      ];
      expect(fasted(_d(2, 9), logs: water), isTrue);
      expect(fasted(_d(3, 11, 59), logs: water), isTrue);
    });

    test('a broken or skipped fast day is not a fast day', () {
      final s = _fastDays(_monBit);
      for (final status in [FastDayStatus.broken, FastDayStatus.skipped]) {
        final logs = [_log(_d(0), status)];
        expect(fasted(_d(0, 9), schedule: s, logs: logs), isFalse);
        expect(fasted(_d(1, 7), schedule: s, logs: logs), isFalse);
      }
    });

    test('a time-restricted day counts from 12:00 only', () {
      final s = _fastDays(_monBit, type: FastDayType.timeRestricted);
      expect(fasted(_d(0, 11, 59), schedule: s), isFalse);
      final check = FastingCalculations.checkWeighIn(
        _d(0, 12),
        const [],
        const [],
        s,
      );
      expect(check.reason, FastedWeighInReason.timeRestrictedDay);
      // Nor the morning after it.
      expect(fasted(_d(1, 7), schedule: s), isFalse);
    });

    test('the override wins either way', () {
      final s = _fastDays(_monBit);
      expect(fasted(_d(0, 7), schedule: s, override: false), isFalse);
      expect(fasted(_d(2, 7), override: true), isTrue);
      final check = FastingCalculations.checkWeighIn(
        _d(2, 7),
        const [],
        const [],
        null,
        fastedOverride: true,
      );
      expect(check.overridden, isTrue);
      expect(check.reason, FastedWeighInReason.override);
    });
  });

  group('training (§5.4)', () {
    test('fastedMinutesAt', () {
      final spans = [
        _fast(_d(0, 20), const Duration(hours: 16)), // Mon 20:00 → Tue 12:00
        _fast(_d(1, 20), Duration.zero, open: true), // Tue 20:00 → running
      ];
      expect(FastingCalculations.fastedMinutesAt(_d(1, 10, 30), spans), 870);
      expect(FastingCalculations.fastedMinutesAt(_d(1, 12), spans), isNull);
      expect(FastingCalculations.fastedMinutesAt(_d(1, 15), spans), isNull);
      expect(FastingCalculations.fastedMinutesAt(_d(2, 8), spans), 12 * 60);
      expect(FastingCalculations.fastedMinutesAt(_d(0, 8), spans), isNull);
    });

    test('trainingContextAt reports the fast day too', () {
      final s = _fastDays(_monBit, type: FastDayType.water, kcal: 0);
      final ctx = FastingCalculations.trainingContextAt(
        _d(0, 17),
        const [],
        const [],
        s,
      );
      expect(ctx.isFasted, isTrue);
      expect(ctx.fastDayType, FastDayType.water);
      expect(ctx.fastedMinutes, isNull);
      final fed = FastingCalculations.trainingContextAt(
        _d(1, 17),
        const [],
        const [],
        s,
      );
      expect(fed.isFasted, isFalse);
    });

    group('fasted vs fed', () {
      final now = _d(100, 12);
      SessionVolumeSample session(
        int template,
        int daysAgo,
        double volume, {
        bool fasted = false,
      }) => SessionVolumeSample(
        templateId: template,
        date: _d(100 - daysAgo, 18),
        volume: volume,
        fastedMinutes: fasted ? 16 * 60 : null,
      );

      test('needs two fasted and two fed sessions per template', () {
        final r = FastingCalculations.fastedVsFed([
          session(1, 1, 1000, fasted: true),
          session(1, 2, 1000, fasted: true),
          session(1, 3, 1000),
          session(2, 4, 1000, fasted: true),
          session(2, 5, 1000),
          session(2, 6, 1000),
        ], now);
        expect(r.hasComparison, isFalse);
        expect(r.volumeChange, isNull);
        expect(r.fastedSessions, 3);
        expect(r.comparedTemplates, 0);
      });

      test('averages the per-template ratios over 90 days', () {
        final r = FastingCalculations.fastedVsFed([
          // Template 1: fasted 960 vs fed 1000 → 0.96.
          session(1, 1, 950, fasted: true),
          session(1, 2, 970, fasted: true),
          session(1, 3, 1000),
          session(1, 4, 1000),
          // Template 2: fasted 2,000 vs fed 2,000 → 1.00.
          session(2, 5, 2000, fasted: true),
          session(2, 6, 2000, fasted: true),
          session(2, 7, 1900),
          session(2, 8, 2100),
          // Outside the window: ignored.
          session(2, 91, 100, fasted: true),
          session(2, 95, 100, fasted: true),
        ], now);
        expect(r.comparedTemplates, 2);
        expect(r.fastedSessions, 4);
        expect(r.volumeChange, closeTo(-0.02, 1e-9));
      });
    });
  });
}
