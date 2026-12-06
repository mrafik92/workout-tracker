import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../database/app_database.dart';
import '../../../models/fasting.dart';
import '../../../utils/weight_goal_calculations.dart';
import '../../../utils/weight_goal_ui.dart';
import '../../../widgets/ui/ui.dart';

/// A weight-goal verdict as a card header's trailing text ("On track",
/// "Building trend"), in its meaning colour. The Weight Hub's goal card and
/// Today's bodyweight card both use it, so the two always agree.
class WeightVerdictText extends StatelessWidget {
  const WeightVerdictText(this.verdict, {super.key});

  final WeightGoalVerdict verdict;

  @override
  Widget build(BuildContext context) {
    final style = WeightGoalStatusStyle.of(verdict, context.colors);
    return Text(
      style.label,
      style: context.type.meta.copyWith(
        color: style.color,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// A fasted weigh-in's metadata (fasting spec §5.2, §6.5): "Fasted 22 h"
/// after a timed fast, otherwise the reason in a few words. [auto] is the
/// rule's own verdict, for the fast's length when [check] came from the
/// user's override.
String fastedWeighInLabel(
  FastedWeighInCheck check, {
  FastedWeighInCheck? auto,
}) {
  final length = check.fastLength ?? auto?.fastLength;
  final reason = check.reason == FastedWeighInReason.override
      ? auto?.reason ?? FastedWeighInReason.override
      : check.reason;
  return switch (reason) {
    FastedWeighInReason.timedFast when length != null =>
      'Fasted ${length.inHours} h',
    FastedWeighInReason.fastDay => 'Fast day',
    FastedWeighInReason.morningAfterFastDay => 'Morning after a fast day',
    FastedWeighInReason.timeRestrictedDay => 'Late on a time-restricted day',
    _ => 'Fasted',
  };
}

/// "2,600 kcal".
String _kcal(double kcal) =>
    '${NumberFormat('#,##0').format(kcal.round())} kcal';

/// The goal card's fasting lines (fasting spec §5.1, §6.5): today's calorie
/// target, then the plan week's seven targets as a row of small values.
/// Today's value is in `text`, the other days in `textMuted`, and fast days
/// in `accent`.
class FastingWeekTargets extends StatelessWidget {
  const FastingWeekTargets({
    super.key,
    required this.today,
    required this.week,
  });

  /// Today's entry of [week].
  final DayTarget today;

  /// The plan week, Monday to Sunday.
  final List<DayTarget> week;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    bool isToday(DayTarget d) => _day(d.day) == _day(today.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.sm,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                today.isFastDay ? 'Today · fast day' : 'Today',
                style: t.body,
              ),
            ),
            Text(
              _kcal(today.kcal),
              style: t.body.copyWith(
                color: today.isFastDay ? c.accent : c.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (final d in week)
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    spacing: 2,
                    children: [
                      Text(
                        DateFormat('EEE').format(d.day),
                        maxLines: 1,
                        style: isToday(d)
                            ? t.axis.copyWith(color: c.text)
                            : t.axis,
                      ),
                      Text(
                        NumberFormat('#,##0').format(d.kcal.round()),
                        maxLines: 1,
                        style: t.meta.copyWith(
                          color: d.isFastDay
                              ? c.accent
                              : isToday(d)
                              ? c.text
                              : c.textMuted,
                          fontWeight: isToday(d) ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// How much of the history the trend chart shows.
enum WeightRange { month, quarter, plan }

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// The reading a "vs last week" [Delta] compares [latest] against: the most
/// recent weigh-in at least seven days older, or failing that the oldest
/// one. Null with fewer than two weigh-ins. [newestFirst] is sorted newest
/// first and starts with [latest].
BodyweightEntry? weekAgoReference(List<BodyweightEntry> newestFirst) {
  if (newestFirst.length < 2) return null;
  final latestDay = _day(newestFirst.first.date);
  for (final e in newestFirst.skip(1)) {
    if (latestDay.difference(_day(e.date)).inDays >= 7) return e;
  }
  return newestFirst.last;
}

/// The hub's top card, read like a position screen: the current weight as
/// the one big number, how it moved since last week, the trend line against
/// the planned pace (dashed), and a [Segmented] for the range.
class WeightTrendCard extends StatefulWidget {
  const WeightTrendCard({
    super.key,
    required this.weighIns,
    required this.chartPoints,
    required this.higherIsBetter,
    this.fastedEntryIds = const {},
    this.fastDays = const [],
    this.now,
  });

  /// Every weigh-in, newest first.
  final List<BodyweightEntry> weighIns;

  /// The plan's chart series: actual readings since the plan started (the
  /// first is the start weight) and the projected weight on each date.
  final List<WeightChartPoint> chartPoints;

  /// Colours the [Delta]: see [Delta.of].
  final bool? higherIsBetter;

  /// Weigh-ins the trend leaves out as fasted (fasting spec §5.2), drawn as
  /// hollow points in the 1M and 3M ranges. The plan range reads
  /// [WeightChartPoint.fasted]. Empty while fasting is off.
  final Set<int> fastedEntryIds;

  /// Fast days, drawn as small ticks on the x axis (fasting spec §5.3).
  /// Empty while fasting is off.
  final List<DateTime> fastDays;

  /// Today, for tests.
  final DateTime? now;

  @override
  State<WeightTrendCard> createState() => _WeightTrendCardState();
}

class _WeightTrendCardState extends State<WeightTrendCard> {
  WeightRange _range = WeightRange.plan;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final entries = widget.weighIns;
    final latest = entries.isNotEmpty ? entries.first : null;
    final ref = weekAgoReference(entries);
    final gapDays = latest == null || ref == null
        ? 0
        : _day(latest.date).difference(_day(ref.date)).inDays;

    final series = _series();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  label: 'Current weight',
                  value: latest?.weightKg.toStringAsFixed(1) ?? '—',
                  unit: 'kg',
                  caption: latest == null
                      ? 'No weigh-ins yet'
                      : 'Weighed ${DateFormat('EEE, d MMM').format(latest.date)}',
                ),
              ),
              if (latest != null && ref != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 2,
                    children: [
                      Delta.of(
                        latest.weightKg - ref.weightKg,
                        suffix: ' kg',
                        higherIsBetter: widget.higherIsBetter,
                      ),
                      Text(
                        gapDays >= 7 && gapDays < 14
                            ? 'vs last week'
                            : 'since ${DateFormat('d MMM').format(ref.date)}',
                        style: t.meta,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (series == null)
            Text(
              _range == WeightRange.plan
                  ? 'Log a couple more weigh-ins to see your trend chart.'
                  : 'No weigh-ins in the last '
                        '${_range == WeightRange.month ? 'month' : '3 months'}.',
              style: t.meta,
            )
          else ...[
            _WeightLineChart(series: series),
            if (series.showsPlan)
              Text('Dashed line: your planned pace', style: t.meta),
          ],
          if (_hasAnyChart)
            Segmented<WeightRange>(
              options: const [
                SegmentOption(WeightRange.month, '1M'),
                SegmentOption(WeightRange.quarter, '3M'),
                SegmentOption(WeightRange.plan, 'Plan'),
              ],
              selected: _range,
              onChanged: (r) => setState(() => _range = r),
            ),
        ],
      ),
    );
  }

  /// Whether any range can draw a line: the plan chart, or two readings.
  bool get _hasAnyChart =>
      widget.chartPoints.length >= 2 || widget.weighIns.length >= 2;

  _Series? _series() {
    final points = widget.chartPoints;
    if (_range == WeightRange.plan) {
      // The planned line shows from day one; the actual line joins it as
      // readings come in.
      if (points.length < 2) return null;
      final origin = _day(points.first.date);
      double x(DateTime d) => _day(d).difference(origin).inDays.toDouble();
      final maxX = points.map((p) => x(p.date)).reduce((a, b) => a > b ? a : b);
      return _Series(
        origin: origin,
        maxX: maxX <= 0 ? 1 : maxX,
        actual: [
          for (final p in points)
            if (p.actualKg != null) FlSpot(x(p.date), p.actualKg!),
        ],
        plan: [for (final p in points) FlSpot(x(p.date), p.projectedKg)],
        fastedX: {
          for (final p in points)
            if (p.actualKg != null && p.fasted) x(p.date),
        },
        fastDayX: [for (final d in widget.fastDays) x(d)],
      );
    }

    final today = _day(widget.now ?? DateTime.now());
    final days = _range == WeightRange.month ? 30 : 91;
    final origin = today.subtract(Duration(days: days));
    double x(DateTime d) => _day(d).difference(origin).inDays.toDouble();

    // One reading per day (the last logged wins), oldest first.
    final byDay = <DateTime, BodyweightEntry>{};
    final asc = [...widget.weighIns]..sort((a, b) => a.date.compareTo(b.date));
    for (final e in asc) {
      byDay[_day(e.date)] = e;
    }
    final inside = byDay.entries.where((e) => !e.key.isBefore(origin)).toList();
    if (inside.isEmpty) return null;
    // The last reading before the window carries the line in from the edge.
    final before = byDay.entries.where((e) => e.key.isBefore(origin)).toList();
    final actual = [
      if (before.isNotEmpty)
        FlSpot(x(before.last.key), before.last.value.weightKg),
      for (final e in inside) FlSpot(x(e.key), e.value.weightKg),
    ];
    return _Series(
      origin: origin,
      maxX: days.toDouble(),
      clipped: true,
      actual: actual,
      plan: [for (final p in points) FlSpot(x(p.date), p.projectedKg)],
      fastedX: {
        for (final e in inside)
          if (widget.fastedEntryIds.contains(e.value.id)) x(e.key),
      },
      fastDayX: [for (final d in widget.fastDays) x(d)],
    );
  }
}

/// Chart data on a day axis: x is days since [origin], shown from 0 to
/// [maxX]; spots outside are clipped.
class _Series {
  const _Series({
    required this.origin,
    required this.maxX,
    required this.actual,
    required this.plan,
    this.clipped = false,
    this.fastedX = const {},
    this.fastDayX = const [],
  });

  /// Whether lines run past the window and need clipping.
  final bool clipped;

  final DateTime origin;
  final double maxX;
  final List<FlSpot> actual;
  final List<FlSpot> plan;

  /// x of the [actual] readings the trend leaves out as fasted: hollow.
  final Set<double> fastedX;

  /// x of every fast day; only those inside the window are drawn.
  final List<double> fastDayX;

  /// The fast days inside the window, as ticks.
  List<double> get visibleFastDayX => [
    for (final x in fastDayX)
      if (x >= 0 && x <= maxX) x,
  ];

  /// Whether a stretch of the planned line falls inside the window.
  bool get showsPlan =>
      plan.length >= 2 && plan.first.x < maxX && plan.last.x > 0;
}

class _WeightLineChart extends StatelessWidget {
  const _WeightLineChart({required this.series});

  final _Series series;

  /// Linear value of [spots] at [x], or null outside them.
  static double? _at(List<FlSpot> spots, double x) {
    if (spots.isEmpty || x < spots.first.x || x > spots.last.x) return null;
    for (var i = 1; i < spots.length; i++) {
      final a = spots[i - 1], b = spots[i];
      if (x <= b.x) {
        if (b.x == a.x) return b.y;
        return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x);
      }
    }
    return spots.last.y;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppChartStyle.of(context);
    final maxX = series.maxX;
    bool visible(FlSpot p) => p.x >= 0 && p.x <= maxX;

    // Fit the y range to what is on screen, including where each line
    // crosses the chart's edges.
    final ys = <double>[
      for (final p in series.actual)
        if (visible(p)) p.y,
      if (series.showsPlan)
        for (final p in series.plan)
          if (visible(p)) p.y,
      for (final line in [series.actual, if (series.showsPlan) series.plan])
        for (final x in [0.0, maxX]) ?_at(line, x),
    ];
    final lo = ys.reduce((a, b) => a < b ? a : b);
    final hi = ys.reduce((a, b) => a > b ? a : b);
    final pad = hi - lo < 1 ? 0.5 : (hi - lo) * 0.12;

    final last = maxX.round();
    final labelled = {0, last ~/ 2, last};
    DateTime dateAt(double x) => series.origin.add(Duration(days: x.round()));
    final minY = lo - pad;

    // A fasted reading is a hollow point; the others draw no dot (a lone
    // reading gets a filled one so it shows at all).
    final fasted = series.fastedX;
    final hollow = FlDotCirclePainter(
      radius: 3.5,
      color: s.colors.surface,
      strokeColor: s.data,
      strokeWidth: 2,
    );
    final single = series.actual.length == 1;
    final actualLine = s
        .line(series.actual)
        .copyWith(
          dotData: FlDotData(
            show: single || fasted.isNotEmpty,
            checkToShowDot: (spot, bar) => single || fasted.contains(spot.x),
            getDotPainter: (spot, percent, bar, index) =>
                fasted.contains(spot.x)
                ? hollow
                : FlDotCirclePainter(radius: 4, color: s.data, strokeWidth: 0),
          ),
        );

    // Fast days are ticks on the x axis: lone points (null spots between
    // them, so no line joins them) drawn by [_FastDayTick].
    final ticks = series.visibleFastDayX;
    final tickLine = ticks.isEmpty
        ? null
        : LineChartBarData(
            spots: [
              for (final (i, x) in ticks.indexed) ...[
                if (i > 0) FlSpot.nullSpot,
                FlSpot(x, minY),
              ],
            ],
            color: s.colors.accent,
            barWidth: 1,
            dotData: FlDotData(
              getDotPainter: (spot, percent, bar, index) =>
                  _FastDayTick(s.colors.accent),
            ),
            belowBarData: BarAreaData(show: false),
          );
    final planIndex = series.showsPlan ? 0 : -1;
    final tickIndex = tickLine == null ? -1 : (series.showsPlan ? 2 : 1);

    return SizedBox(
      height: 160,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: maxX,
          minY: minY,
          maxY: hi + pad,
          // Lines that start before the window are cut at its edges; the
          // plan view fits everything, so nothing (an end dot) is cut.
          clipData: series.clipped
              ? const FlClipData.horizontal()
              : const FlClipData.none(),
          lineBarsData: [
            if (series.showsPlan) s.guideLine(series.plan),
            actualLine,
            ?tickLine,
          ],
          titlesData: s.titles(
            bottom: (i) => labelled.contains(i) && i >= 0 && i <= last
                ? DateFormat('MMM d').format(dateAt(i.toDouble()))
                : '',
            left: AppChartStyle.compact,
          ),
          gridData: s.grid,
          borderData: s.xAxis,
          lineTouchData: s.lineTouch((spot) {
            final kg = '${spot.y.toStringAsFixed(1)} kg';
            final date = DateFormat('MMM d').format(dateAt(spot.x));
            final bar = spot is LineBarSpot ? spot.barIndex : null;
            if (bar == tickIndex) return 'Fast day · $date';
            if (bar == planIndex) return 'Plan $kg';
            return fasted.contains(spot.x)
                ? '$kg · $date · fasted'
                : '$kg · $date';
          }),
        ),
        duration: const Duration(milliseconds: 250),
      ),
    );
  }
}

/// A fast day's mark on the chart's x axis: a short upright tick standing
/// on the axis.
class _FastDayTick extends FlDotPainter {
  const _FastDayTick(this.color);

  final Color color;

  static const double _height = 6;
  static const double _width = 2;

  @override
  void draw(Canvas canvas, FlSpot spot, Offset offsetInCanvas) {
    canvas.drawLine(
      offsetInCanvas,
      offsetInCanvas.translate(0, -_height),
      Paint()
        ..color = color
        ..strokeWidth = _width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  Size getSize(FlSpot spot) => const Size(_width, _height);

  @override
  Color get mainColor => color;

  @override
  FlDotPainter lerp(FlDotPainter a, FlDotPainter b, double t) =>
      t < 0.5 ? a : b;

  @override
  List<Object?> get props => [color];
}

/// One weigh-in in the hub's log: the date (and note), the change since the
/// previous reading, the weight, and a delete action. A fasted weigh-in says
/// so first in its metadata ("Fasted 22 h", fasting spec §6.5).
class WeighInRow extends StatelessWidget {
  const WeighInRow({
    super.key,
    required this.entry,
    required this.previous,
    required this.higherIsBetter,
    required this.onDelete,
    this.fastedLabel,
  });

  final BodyweightEntry entry;

  /// "Fasted 22 h" when the trend leaves this weigh-in out; null otherwise
  /// and while fasting is off.
  final String? fastedLabel;

  /// The reading before this one, for the change; null for the first.
  final BodyweightEntry? previous;
  final bool? higherIsBetter;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final note = entry.notes;
    final prev = previous;
    final meta = [?fastedLabel, if (note != null && note.isNotEmpty) note];
    return ListRow(
      title: DateFormat('EEE, d MMM y').format(entry.date),
      subtitle: meta.isEmpty ? null : meta.join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpace.md,
        children: [
          if (prev != null)
            Delta.of(
              entry.weightKg - prev.weightKg,
              higherIsBetter: higherIsBetter,
            ),
          Text('${entry.weightKg.toStringAsFixed(1)} kg', style: t.body),
          IconAction.bare(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Delete weigh-in',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
