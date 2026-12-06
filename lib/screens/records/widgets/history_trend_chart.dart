import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';
import 'records_format.dart';

/// One point of a [HistoryTrendChart].
class TrendPoint {
  const TrendPoint(this.date, this.value);

  final DateTime date;
  final double value;
}

/// A lift's trend over its sessions in the shared chart style: 2.5 `accent`
/// line, no fill, no grid, an x-axis baseline with three date labels under
/// it, values on the left, and a tooltip ("62.5 kg · Dec 1") on touch.
/// Needs at least two [points].
class HistoryTrendChart extends StatelessWidget {
  const HistoryTrendChart({
    super.key,
    required this.points,
    required this.format,
    this.height = 160,
  });

  final List<TrendPoint> points;

  /// Formats a value for the tooltip ("62.5 kg").
  final String Function(double value) format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final s = AppChartStyle.of(context);
    if (points.length < 2) return SizedBox(height: height);

    final values = [for (final p in points) p.value];
    final lo = values.reduce((a, b) => a < b ? a : b);
    final hi = values.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? 1.0 : (hi - lo) * 0.12;
    final last = points.length - 1;
    final labelled = {0, last ~/ 2, last};

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: lo - pad,
          maxY: hi + pad,
          lineBarsData: [
            s.line([
              for (var i = 0; i < points.length; i++)
                FlSpot(i.toDouble(), points[i].value),
            ]),
          ],
          titlesData: s.titles(
            bottom: (i) => labelled.contains(i) && i >= 0 && i <= last
                ? fmtAxisDate(points[i].date)
                : '',
            left: AppChartStyle.compact,
          ),
          gridData: s.grid,
          borderData: s.xAxis,
          lineTouchData: s.lineTouch((spot) {
            final p = points[spot.x.toInt()];
            return '${format(p.value)} · ${fmtAxisDate(p.date)}';
          }),
        ),
        duration: const Duration(milliseconds: 250),
      ),
    );
  }
}
