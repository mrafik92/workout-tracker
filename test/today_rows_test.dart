import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/weekly_pr_entry.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/shell_providers.dart';
import 'package:workout_tracker/screens/home/widgets/flash_workout_home_card.dart';
import 'package:workout_tracker/screens/home/widgets/supplements_home_card.dart';
import 'package:workout_tracker/screens/home/widgets/this_week_card.dart';
import 'package:workout_tracker/screens/records/personal_records_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Today's lists read the same way: every row ends in a round action, and
/// section actions sit top right. "This week" is one card that links to the
/// week's PRs in Progress → Goals.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget host(Widget child, {AppDatabase? db}) {
    final app = MaterialApp(
      theme: AppThemeData.dark(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: child,
        ),
      ),
    );
    return ProviderScope(
      overrides: [if (db != null) databaseProvider.overrideWithValue(db)],
      child: app,
    );
  }

  group('RoundAction', () {
    testWidgets('shows its icon idle and a check when done', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          Column(
            children: [
              RoundAction(
                icon: Icons.play_arrow_rounded,
                label: 'Start Quick Abs',
                onPressed: () => taps++,
              ),
              const RoundAction(
                icon: Icons.play_arrow_rounded,
                label: 'Do Grip again',
                state: RoundActionState.done,
              ),
            ],
          ),
        ),
      );
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Start Quick Abs'));
      expect(taps, 1);
      expect(find.byTooltip('Do Grip again'), findsOneWidget);
    });
  });

  testWidgets('DayDots ends on today, with seven letters', (tester) async {
    // A Saturday: the row runs Sunday to Saturday.
    await tester.pumpWidget(
      host(
        DayDots(
          days: const [false, true, false, false, true, false, true],
          today: DateTime(2026, 12, 5),
        ),
      ),
    );
    final letters = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(DayDots),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .toList();
    expect(letters, ['S', 'M', 'T', 'W', 'T', 'F', 'S']);
    expect(find.bySemanticsLabel('3 of the last 7 days'), findsOneWidget);
  });

  testWidgets('supplements: "Take all" top right, then "Manage"', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.dailyTasksDao.insertTask(
      DailyTasksCompanion.insert(name: 'Creatine'),
    );
    await db.dailyTasksDao.insertTask(
      DailyTasksCompanion.insert(name: 'Omega 3'),
    );
    final tasks = await db.dailyTasksDao.getAllTasks();

    await tester.pumpWidget(host(SupplementsHomeCard(tasks: tasks), db: db));
    await tester.pumpAndSettle();

    // In the header, above the first row; each row ends in a round check.
    final takeAll = tester.getRect(find.text('Take all'));
    expect(takeAll.bottom, lessThan(tester.getRect(find.text('Creatine')).top));
    expect(find.byType(RoundAction), findsNWidgets(2));
    expect(find.byType(DoneToggle), findsNothing);

    await tester.tap(find.byTooltip('Take Creatine'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.text('Take all'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('Take all'), findsNothing);
    expect(find.text('Manage'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('flash workouts offer "New", even with none yet', (tester) async {
    await tester.pumpWidget(host(const FlashWorkoutsHomeCard(workouts: [])));
    expect(find.text('FLASH WORKOUTS'), findsOneWidget);
    expect(find.text('Make a flash workout'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
  });

  group('This week card', () {
    testWidgets('each part opens its own detail; PRs link out', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        host(
          ThisWeekCardView(
            overload: const Text('Overload part'),
            bodyweight: const Text('Bodyweight part'),
            onOverload: () => opened.add('overload'),
            onBodyweight: () => opened.add('bodyweight'),
            prs: const [
              WeeklyPREntry(exerciseName: 'Bench Press', weightKg: 60, reps: 8),
              WeeklyPREntry(exerciseName: 'Back Squat', weightKg: 90, reps: 5),
              WeeklyPREntry(exerciseName: 'Row', weightKg: 50, reps: 10),
            ],
            onPrs: () => opened.add('prs'),
          ),
        ),
      );
      await tester.tap(find.text('Overload part'));
      await tester.tap(find.text('Bodyweight part'));
      await tester.tap(find.text('3 new personal records'));
      expect(opened, ['overload', 'bodyweight', 'prs']);
      expect(find.text('Bench Press, Back Squat and 1 more'), findsOneWidget);
    });

    testWidgets('no PR row in a week without PRs', (tester) async {
      await tester.pumpWidget(
        host(
          const ThisWeekCardView(
            overload: Text('Overload part'),
            bodyweight: Text('Bodyweight part'),
          ),
        ),
      );
      expect(find.textContaining('personal record'), findsNothing);
    });
  });

  testWidgets('a page request moves Progress to that page', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: const PersonalRecordsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All lifts'));
    await tester.pumpAndSettle();
    expect(find.text('LIFT GOALS'), findsNothing);

    container.read(progressPageRequestProvider.notifier).state = (
      page: ProgressPage.goals,
      serial: 1,
    );
    await tester.pumpAndSettle();
    expect(find.text('LIFT GOALS'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await db.close();
  });
}
