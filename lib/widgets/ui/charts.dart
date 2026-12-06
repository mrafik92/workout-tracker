import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shared styling for `fl_chart` so every chart reads as one system:
/// bars radius 6 in `accent` (empty or future bars `surfaceHigh`), lines
/// 2.5 in `accent` with no fill and no dots, no grid, no border, axis text
/// 11 in `textFaint`. A plan or target under the data is a dashed
/// [guideLine].
///
/// ```dart
/// final s = AppChartStyle.of(context);
/// BarChart(BarChartData(
///   barGroups: [for (final (i, v) in values.indexed) s.barGroup(i, v)],
///   titlesData: s.titles(bottom: (i) => days[i]),
///   gridData: s.grid, borderData: s.border, barTouchData: s.noBarTouch,
/// ));
/// ```
class AppChartStyle {
  const AppChartStyle._(this.colors, this.axisText, this.tooltipText);

  factory AppChartStyle.of(BuildContext context) => AppChartStyle._(
    context.colors,
    context.type.axis,
    context.type.meta.copyWith(color: context.colors.text),
  );

  final AppColors colors;

  /// 11 / 500 in `textFaint`.
  final TextStyle axisText;

  /// `meta` in `text`, for [lineTouch] tooltips.
  final TextStyle tooltipText;

  static const double barRadius = 6;
  static const double lineWidth = 2.5;

  /// Data colour for bars and lines.
  Color get data => colors.accent;

  /// Empty, future or zero bars.
  Color get empty => colors.surfaceHigh;

  /// One bar. [empty] draws the `surfaceHigh` placeholder bar (zero or future
  /// periods): pass a small [y] so it still shows as a stub.
  BarChartRodData bar(double y, {bool empty = false, double width = 18}) =>
      BarChartRodData(
        toY: y,
        width: width,
        color: empty ? this.empty : data,
        borderRadius: BorderRadius.circular(barRadius),
      );

  /// A bar group at [x] holding a single [bar].
  BarChartGroupData barGroup(
    int x,
    double y, {
    bool empty = false,
    double width = 18,
  }) => BarChartGroupData(
    x: x,
    barRods: [bar(y, empty: empty, width: width)],
  );

  /// A data line: 2.5 `accent`, gently curved, no dots, no fill.
  LineChartBarData line(List<FlSpot> spots, {bool curved = true}) =>
      LineChartBarData(
        spots: spots,
        isCurved: curved,
        curveSmoothness: 0.2,
        preventCurveOverShooting: true,
        color: data,
        barWidth: lineWidth,
        isStrokeCapRound: true,
        isStrokeJoinRound: true,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: false),
      );

  /// A reference line drawn under a [line] (a plan or a target pace): 1.5
  /// dashed `textMuted`, straight, no dots, no fill. Name it in plain text
  /// under the chart ("Dashed line: planned pace"); no legend dots.
  LineChartBarData guideLine(List<FlSpot> spots) => LineChartBarData(
    spots: spots,
    isCurved: false,
    color: colors.textMuted,
    barWidth: 1.5,
    dashArray: const [5, 4],
    dotData: const FlDotData(show: false),
    belowBarData: BarAreaData(show: false),
  );

  /// No grid lines.
  FlGridData get grid => const FlGridData(show: false);

  /// No chart border.
  FlBorderData get border => FlBorderData(show: false);

  /// The x axis of a full-size chart: a 1-point `textFaint` baseline under
  /// the data, with the date labels under it. Sparklines and mini bars in a
  /// card keep [border] (none).
  FlBorderData get xAxis => FlBorderData(
    show: true,
    border: Border(bottom: BorderSide(color: colors.textFaint, width: 1)),
  );

  /// A y-axis label without trailing zeros, thousands as "k": 82, 82.5,
  /// 12.4k.
  static String compact(double v) {
    String trim(double x) {
      final s = x.toStringAsFixed(1);
      return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    }

    return v.abs() >= 1000 ? '${trim(v / 1000)}k' : trim(v);
  }

  /// Disables bar tooltips (most in-card charts are glanceable only).
  BarTouchData get noBarTouch => BarTouchData(enabled: false);

  /// Disables line tooltips.
  LineTouchData get noLineTouch => const LineTouchData(enabled: false);

  /// Line tooltips for a full-size chart (exercise history): a
  /// `surfaceHigh` box with [label] for the touched point, a hairline
  /// `textFaint` guide and an `accent` dot. No border, no shadow.
  LineTouchData lineTouch(String Function(FlSpot spot) label) => LineTouchData(
    touchTooltipData: LineTouchTooltipData(
      getTooltipColor: (_) => colors.surfaceHigh,
      tooltipRoundedRadius: AppRadius.small,
      tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      fitInsideHorizontally: true,
      fitInsideVertically: true,
      getTooltipItems: (spots) => [
        for (final s in spots) LineTooltipItem(label(s), tooltipText),
      ],
    ),
    getTouchedSpotIndicator: (bar, indexes) => [
      for (final _ in indexes)
        TouchedSpotIndicatorData(
          FlLine(color: colors.textFaint, strokeWidth: 1),
          FlDotData(
            getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
              radius: 4,
              color: colors.accent,
              strokeWidth: 0,
            ),
          ),
        ),
    ],
  );

  /// Axis titles: only the sides you pass get labels, in [axisText].
  /// [bottom] and [left] map an axis value to its label ('' to skip one).
  /// Left labels fall on round steps (or every [leftInterval]), never on
  /// the chart's padded top and bottom edges.
  FlTitlesData titles({
    String Function(int value)? bottom,
    String Function(double value)? left,
    double leftReserved = 32,
    double? leftInterval,
  }) {
    const off = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return FlTitlesData(
      topTitles: off,
      rightTitles: off,
      bottomTitles: bottom == null
          ? off
          : AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: 1,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  space: 6,
                  // Keep the first and last labels inside the chart.
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(bottom(v.toInt()), style: axisText),
                ),
              ),
            ),
      leftTitles: left == null
          ? off
          : AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: leftReserved,
                interval: leftInterval,
                minIncluded: false,
                maxIncluded: false,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(left(v), style: axisText),
                ),
              ),
            ),
    );
  }
}

/// A small bar chart without axes for a card ("Volume this week").
/// Bars with a null or zero value draw as `surfaceHigh` stubs. [dimmed]
/// indices are shown at reduced emphasis (earlier weeks beside the current
/// one). Optional [labels] ("W1"…) sit under the bars in `axis`; the label
/// of a bar that isn't dimmed is drawn in `accent`. Bars rise from [floor]
/// (0 by default): a higher floor makes small differences between large
/// values visible.
class MiniBars extends StatelessWidget {
  const MiniBars({
    super.key,
    required this.values,
    this.height = 48,
    this.dimmed = const {},
    this.labels,
    this.floor = 0,
  }) : assert(labels == null || labels.length == values.length);

  final List<double?> values;
  final double height;
  final Set<int> dimmed;
  final List<String>? labels;
  final double floor;

  @override
  Widget build(BuildContext context) {
    final names = labels;
    if (names == null) return _bars(context);
    final c = context.colors;
    final t = context.type;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _bars(context),
        const SizedBox(height: AppSpace.xs),
        Row(
          children: [
            for (var i = 0; i < names.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Text(
                  names[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: dimmed.contains(i)
                      ? t.axis
                      : t.axis.copyWith(color: c.accent),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _bars(BuildContext context) {
    final c = context.colors;
    final max = values.fold<double>(0, (m, v) => v != null && v > m ? v : m);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(
                  end: (values[i] ?? 0) <= floor || max <= floor
                      ? 0
                      : (values[i]! - floor) / (max - floor),
                ),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                builder: (context, f, _) {
                  final empty = (values[i] ?? 0) <= 0;
                  return Container(
                    height: empty ? 12 : (height * f).clamp(12.0, height),
                    decoration: BoxDecoration(
                      color: empty
                          ? c.surfaceHigh
                          : (dimmed.contains(i) ? c.accentDim : c.accent),
                      borderRadius: BorderRadius.circular(
                        AppChartStyle.barRadius,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A line without axes or grid for a card (weight trend, e1RM trend):
/// 2.5 `accent`, no fill. An optional [guide] (a plan, a target pace) is
/// drawn under it as a dashed [AppChartStyle.guideLine], point for point
/// with [values] (a guide of another length is ignored). Name the guide in
/// plain text next to the chart.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.height = 56,
    this.guide,
  });

  final List<double> values;
  final double height;
  final List<double>? guide;

  @override
  Widget build(BuildContext context) {
    final s = AppChartStyle.of(context);
    if (values.length < 2) return SizedBox(height: height);
    final plan = guide?.length == values.length ? guide : null;
    final all = [...values, ...?plan];
    final lo = all.reduce((a, b) => a < b ? a : b);
    final hi = all.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? 1.0 : (hi - lo) * 0.12;
    List<FlSpot> spots(List<double> ys) => [
      for (var i = 0; i < ys.length; i++) FlSpot(i.toDouble(), ys[i]),
    ];
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: lo - pad,
          maxY: hi + pad,
          lineBarsData: [
            if (plan != null) s.guideLine(spots(plan)),
            s.line(spots(values)),
          ],
          titlesData: s.titles(),
          gridData: s.grid,
          borderData: s.border,
          lineTouchData: s.noLineTouch,
        ),
        duration: Duration.zero,
      ),
    );
  }
}

/// One part of a [BreakdownBar] and its [BreakdownLegend] entry: a count,
/// what it counts ("weight up") and its colour. Use a meaning colour
/// (`success`, `danger`) or `accent`. A neutral part fills with `textFaint`
/// and passes `textColor: textMuted`, since `textFaint` is too faint to read.
class BreakdownPart {
  const BreakdownPart({
    required this.value,
    required this.label,
    required this.color,
    this.textColor,
    this.onTap,
  });

  final int value;
  final String label;

  /// The bar segment's fill, and the legend count's colour by default.
  final Color color;

  /// The legend count's colour when it differs from [color].
  final Color? textColor;

  /// Opens what the part counts (its legend entry is the tap target).
  final VoidCallback? onTap;

  /// "6 weight up".
  String get text => '$value $label';
}

/// A thin bar split into [parts] by their counts ("how this week's lifts
/// went"), with a 2-point gap between parts. Parts with no count are left
/// out. Pair it with a [BreakdownLegend] under it.
class BreakdownBar extends StatelessWidget {
  const BreakdownBar({super.key, required this.parts, this.height = 8});

  final List<BreakdownPart> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final p in parts)
        if (p.value > 0) p,
    ];
    if (shown.isEmpty) return SizedBox(height: height);
    return Semantics(
      label: shown.map((p) => p.text).join(', '),
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: shown[i].value,
                    child: ColoredBox(color: shown[i].color),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The key to a [BreakdownBar]: each part's count in its colour, then its
/// label in `meta` ("**6** weight up   **2** reps up"). No dots or pills;
/// the coloured count is the key. Parts with no count are left out. A part
/// with an `onTap` is a button.
class BreakdownLegend extends StatelessWidget {
  const BreakdownLegend({super.key, required this.parts});

  final List<BreakdownPart> parts;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return Wrap(
      spacing: AppSpace.md,
      children: [
        for (final p in parts)
          if (p.value > 0)
            Semantics(
              button: p.onTap != null,
              label: p.text,
              excludeSemantics: true,
              child: InkWell(
                onTap: p.onTap,
                borderRadius: BorderRadius.circular(AppRadius.small),
                highlightColor: c.pressedOverlay,
                splashColor: c.pressedOverlay,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${p.value}',
                          style: t.meta.copyWith(
                            color: p.textColor ?? p.color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(text: ' ${p.label}', style: t.meta),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
