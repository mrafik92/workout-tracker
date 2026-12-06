import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/weekly_pr_entry.dart';
import 'package:workout_tracker/providers/home_providers.dart';
import 'package:workout_tracker/screens/home/widgets/progressive_overload_card.dart';
import 'package:workout_tracker/screens/records/widgets/weekly_pr_list.dart';
import 'package:workout_tracker/screens/home/widgets/weight_goal_card.dart';
import 'package:workout_tracker/providers/weight_goal_providers.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Today's "This week" cards share one anatomy: an icon and a title saying
/// what the card is, then the value, a caption and a status line under it.
/// The overload card keeps the breakdown and the weekly bars, and the
/// bodyweight card the next weigh-in and today's calories.
void main() {
  Widget host(Widget child) => MaterialApp(
    theme: AppThemeData.dark(),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(children: [child]),
      ),
    ),
  );

  ProgressiveOverloadSummary summary({
    int up = 0,
    int reps = 0,
    int held = 0,
    int dropped = 0,
    int firstTime = 0,
    double? vsWeek1,
    List<({int week, double pctGain})> weekBars = const [],
  }) => ProgressiveOverloadSummary(
    weightUpCount: up,
    repsOrTimeUpCount: reps,
    heldCount: held,
    droppedCount: dropped,
    firstTimeCount: firstTime,
    vsWeek1Pct: vsWeek1,
    weekBars: weekBars,
  );

  testWidgets('first-time lifts read as new, not "baseline"', (tester) async {
    await tester.pumpWidget(
      host(ProgressiveOverloadBody(summary: summary(firstTime: 4))),
    );
    expect(find.text('Progressive overload'), findsOneWidget);
    expect(find.textContaining('new lifts'), findsOneWidget);
    expect(find.text('Beat them next week to score progress'), findsOneWidget);
    expect(find.textContaining('aseline'), findsNothing);
  });

  testWidgets('overload shows the breakdown, week 1 and the weekly bars', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        ProgressiveOverloadBody(
          summary: summary(
            up: 6,
            reps: 2,
            held: 3,
            dropped: 2,
            vsWeek1: 12.1,
            weekBars: const [
              (week: 1, pctGain: 2),
              (week: 2, pctGain: 5),
              (week: 3, pctGain: 7),
              (week: 4, pctGain: 12),
            ],
          ),
        ),
      ),
    );
    // 8 of 13 progressed: 62%.
    expect(find.textContaining('62%'), findsOneWidget);
    expect(find.text('8 of 13 lifts beat their last session'), findsOneWidget);
    expect(find.byType(BreakdownBar), findsOneWidget);
    for (final part in ['6 weight up', '2 reps up', '3 held', '2 dropped']) {
      expect(find.bySemanticsLabel(part), findsOneWidget);
    }
    for (final w in ['W1', 'W2', 'W3', 'W4']) {
      expect(find.text(w), findsOneWidget);
    }
    // The change vs week 1 sits under the caption, not top right, and the
    // breakdown bar spans the card under both.
    final caption = tester.getRect(find.textContaining('lifts beat'));
    final status = tester.getRect(find.textContaining('vs week 1'));
    expect(status.top, greaterThan(caption.bottom - 1));
    expect(status.left, moreOrLessEquals(caption.left));
    // Every part is a visible segment of the bar's full height.
    final segments = find.descendant(
      of: find.byType(BreakdownBar),
      matching: find.byType(ColoredBox),
    );
    expect(segments, findsNWidgets(4));
    for (final e in segments.evaluate()) {
      expect(tester.getSize(find.byWidget(e.widget)).height, 8);
    }
    final bar = tester.getRect(find.byType(BreakdownBar));
    final weeks = tester.getRect(find.byType(MiniBars));
    expect(bar.top, greaterThan(weeks.bottom - 1));
    expect(bar.right, moreOrLessEquals(weeks.right));
  });

  testWidgets('each breakdown count opens its lifts', (tester) async {
    final opened = <OverloadBucket>[];
    await tester.pumpWidget(
      host(
        ProgressiveOverloadBody(
          summary: summary(up: 6, reps: 2, held: 3, dropped: 2),
          onBucket: opened.add,
        ),
      ),
    );
    for (final part in ['6 weight up', '2 reps up', '3 held', '2 dropped']) {
      await tester.tap(find.bySemanticsLabel(part));
    }
    expect(opened, [
      OverloadBucket.weightUp,
      OverloadBucket.repsOrTimeUp,
      OverloadBucket.held,
      OverloadBucket.dropped,
    ]);
  });

  testWidgets('no breakdown bar before any lift can be compared', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(ProgressiveOverloadBody(summary: summary(firstTime: 4))),
    );
    expect(find.byType(BreakdownBar), findsNothing);
    expect(find.byType(BreakdownLegend), findsNothing);
  });

  testWidgets('one logged week already shows a column', (tester) async {
    await tester.pumpWidget(
      host(
        ProgressiveOverloadBody(
          summary: summary(
            firstTime: 3,
            weekBars: const [(week: 1, pctGain: 0)],
          ),
        ),
      ),
    );
    expect(find.byType(MiniBars), findsOneWidget);
    expect(find.text('W1'), findsOneWidget);
    await tester.pumpAndSettle();
    // A real column, not an empty stub.
    final bar = find.descendant(
      of: find.byType(MiniBars),
      matching: find.byType(Container),
    );
    expect(tester.getSize(bar.first).height, greaterThan(40));
  });

  testWidgets('a few percent reads as a clear step between weeks', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const WeekStrengthBars(
          bars: [(week: 1, pctGain: 0), (week: 2, pctGain: 5)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bars = find.descendant(
      of: find.byType(MiniBars),
      matching: find.byType(Container),
    );
    final w1 = tester.getSize(bars.at(0)).height;
    final w2 = tester.getSize(bars.at(1)).height;
    expect(w2, greaterThan(w1 * 1.4));
  });

  testWidgets('the breakdown leaves out zeros', (tester) async {
    await tester.pumpWidget(
      host(ProgressiveOverloadBody(summary: summary(up: 3, held: 1))),
    );
    expect(find.bySemanticsLabel('3 weight up'), findsOneWidget);
    expect(find.bySemanticsLabel('1 held'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('reps up|dropped')), findsNothing);
  });

  testWidgets('bodyweight shows the next weigh-in and today\'s calories', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const WeightGoalBody(
          vm: WeightGoalHomeViewModel(
            hasPlan: true,
            verdict: WeightGoalVerdict.behind,
            latestWeightKg: 91.5,
            statusMessage: '',
            daysUntilNextWeighIn: 3,
            todayCalories: 3782,
          ),
          plan: null,
        ),
      ),
    );
    expect(find.text('Bodyweight'), findsOneWidget);
    expect(find.text('91.5'), findsNothing); // part of a rich text
    expect(find.textContaining('91.5'), findsOneWidget);
    expect(
      find.text('Next weigh-in in 3 days · 3782 kcal today'),
      findsOneWidget,
    );
  });

  testWidgets('bodyweight draws the plan dashed under the weigh-ins', (
    tester,
  ) async {
    WeightChartPoint at(int day, double? actual, double planned) =>
        WeightChartPoint(
          date: DateTime(2026, 11, day),
          actualKg: actual,
          projectedKg: planned,
        );
    await tester.pumpWidget(
      host(
        WeightGoalBody(
          vm: WeightGoalHomeViewModel(
            hasPlan: true,
            verdict: WeightGoalVerdict.onTrack,
            latestWeightKg: 90.6,
            statusMessage: '',
            sparkline: [
              at(1, 92, 92),
              at(8, 91.2, 91.5),
              at(15, 90.6, 91),
              at(30, null, 89.5), // the plan's end: not a weigh-in
            ],
          ),
          plan: null,
        ),
      ),
    );
    final spark = tester.widget<Sparkline>(find.byType(Sparkline));
    expect(spark.values, [92, 91.2, 90.6]);
    expect(spark.guide, [92, 91.5, 91]);
    expect(find.text('Dashed: plan'), findsOneWidget);
  });

  testWidgets('bodyweight without a goal asks for one', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      host(
        WeightGoalBody(
          vm: const WeightGoalHomeViewModel(
            hasPlan: false,
            verdict: WeightGoalVerdict.noPlan,
            statusMessage: '',
          ),
          plan: null,
          onSetUp: () => opened++,
        ),
      ),
    );
    expect(find.text('Set your weight goal'), findsOneWidget);
    await tester.tap(find.text('Set goal'));
    expect(opened, 1);
  });

  testWidgets('the PR card titles itself like the tiles', (tester) async {
    await tester.pumpWidget(
      host(
        const AppCard(
          child: WeeklyPRList(
            prs: [
              WeeklyPREntry(
                exerciseName: 'Lat Pulldowns',
                weightKg: 52,
                reps: 10,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(TileHeader), findsOneWidget);
    expect(find.text('Personal records'), findsOneWidget);
    expect(find.byType(StatusBadge), findsNothing);
    expect(find.text('52 kg × 10'), findsOneWidget);
  });
}
