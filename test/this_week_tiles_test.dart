import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/weekly_pr_entry.dart';
import 'package:workout_tracker/providers/home_providers.dart';
import 'package:workout_tracker/screens/home/widgets/progressive_overload_card.dart';
import 'package:workout_tracker/screens/home/widgets/weekly_pr_card.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Train's "This week" cards share one anatomy: an icon and a title saying
/// what the card is, then the value, a caption and a status line under it.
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
    int held = 0,
    int firstTime = 0,
    double? vsWeek1,
  }) => ProgressiveOverloadSummary(
    weightUpCount: up,
    repsOrTimeUpCount: 0,
    heldCount: held,
    droppedCount: 0,
    firstTimeCount: firstTime,
    vsWeek1Pct: vsWeek1,
  );

  testWidgets('first-time lifts read as new, not "baseline"', (tester) async {
    await tester.pumpWidget(
      host(ProgressiveOverloadTile(summary: summary(firstTime: 4))),
    );
    expect(find.text('Overload'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('New lifts'), findsOneWidget);
    expect(find.text('Beat them next week'), findsOneWidget);
    expect(find.textContaining('aseline'), findsNothing);
  });

  testWidgets('the status line sits under the caption, not top right', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        ProgressiveOverloadTile(summary: summary(up: 3, held: 1, vsWeek1: 6)),
      ),
    );
    expect(find.text('3 / 4'), findsOneWidget);
    final title = tester.getRect(find.text('Overload'));
    final caption = tester.getRect(find.text('Lifts progressed'));
    final status = tester.getRect(find.textContaining('vs week 1'));
    expect(status.top, greaterThan(caption.bottom - 1));
    expect(status.left, moreOrLessEquals(caption.left));
    expect(caption.top, greaterThan(title.bottom));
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
