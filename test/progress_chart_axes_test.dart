import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/screens/records/widgets/history_trend_chart.dart';
import 'package:workout_tracker/screens/weight/widgets/weight_hub_cards.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The full-size charts behind the Progress tab (exercise history, weight)
/// draw an x axis: a baseline with dates under it, and values on the left.
/// Reported missing on device: the dates floated under the line with no
/// axis, and there was no scale to read a value from.
void main() {
  final now = DateTime(2026, 12, 6);

  Widget host(Widget child) => MaterialApp(
    theme: AppThemeData.dark(),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );

  void expectAxes(WidgetTester tester) {
    final data = tester.widget<LineChart>(find.byType(LineChart)).data;
    final border = data.borderData;
    expect(border.show, isTrue);
    expect(border.border.bottom.width, greaterThan(0));
    expect(border.border.top.width, 0);
    expect(data.titlesData.bottomTitles.sideTitles.showTitles, isTrue);
    final left = data.titlesData.leftTitles.sideTitles;
    expect(left.showTitles, isTrue);
    // No labels on the padded top and bottom edges.
    expect(left.minIncluded, isFalse);
    expect(left.maxIncluded, isFalse);
  }

  testWidgets('exercise history has an x axis and values', (tester) async {
    await tester.pumpWidget(
      host(
        HistoryTrendChart(
          format: (v) => '$v kg',
          points: [
            for (var i = 0; i < 6; i++)
              TrendPoint(now.subtract(Duration(days: 35 - i * 7)), 80.0 + i),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectAxes(tester);
    expect(find.text('Dec 6'), findsOneWidget);
  });

  testWidgets('the weight chart has an x axis and values', (tester) async {
    BodyweightEntry e(int id, int daysAgo, double kg) => BodyweightEntry(
      syncId: 's$id',
      updatedAt: now,
      id: id,
      date: now.subtract(Duration(days: daysAgo)),
      weightKg: kg,
    );
    final weighIns = [for (var i = 0; i < 6; i++) e(i, i * 4, 88 + i * 0.3)];
    await tester.pumpWidget(
      host(
        WeightTrendCard(
          weighIns: weighIns,
          chartPoints: [
            for (final w in weighIns.reversed)
              WeightChartPoint(
                date: w.date,
                actualKg: w.weightKg,
                projectedKg: w.weightKg,
              ),
          ],
          higherIsBetter: false,
          now: now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectAxes(tester);
  });

  test('axis values drop trailing zeros and shorten thousands', () {
    expect(AppChartStyle.compact(82), '82');
    expect(AppChartStyle.compact(82.5), '82.5');
    expect(AppChartStyle.compact(12400), '12.4k');
    expect(AppChartStyle.compact(3000), '3k');
  });
}
