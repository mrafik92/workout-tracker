import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/home_providers.dart';
import 'package:workout_tracker/screens/weight/weight_goal_setup_screen.dart';
import 'package:workout_tracker/screens/weight/weight_hub_screen.dart';
import 'package:workout_tracker/screens/weight/widgets/weight_hub_cards.dart';
import 'package:workout_tracker/screens/weight/widgets/weight_wheel.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';
import 'package:workout_tracker/utils/weight_goal_ui.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The weight hub, goal setup and weigh-in sheet after the UI rework: same
/// data and actions, built from the kit.
void main() {
  late AppDatabase db;

  setUpAll(() {
    FlutterLocalNotificationsPlatform.instance = _FakeNotifications();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  final today = DateTime.now();
  DateTime daysAgo(int d) =>
      DateTime(today.year, today.month, today.day - d, 8);

  Future<void> seedPlan({double target = 66, String goal = 'lose'}) =>
      db.userProfileDao.upsertProfile(
        UserProfilesCompanion(
          name: const Value(''),
          gender: const Value('male'),
          age: const Value(25),
          heightCm: const Value(170),
          weightKg: const Value(70),
          targetWeightKg: Value(target),
          fitnessGoal: Value(goal),
          activityLevel: const Value('moderate'),
          weeklyRateKg: const Value(0.5),
          planStartDate: Value(daysAgo(14)),
          planStartWeightKg: const Value(70),
          planTargetDate: Value(daysAgo(14).add(const Duration(days: 56))),
          weighInIntervalDays: const Value(7),
          weighInRemindersEnabled: const Value(false),
        ),
      );

  Future<void> weighIn(int daysBack, double kg, {String? note}) =>
      db.bodyweightDao.insertBodyweight(
        BodyweightEntriesCompanion(
          date: Value(daysAgo(daysBack)),
          weightKg: Value(kg),
          notes: Value(note),
        ),
      );

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppThemeData.dark(), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls the screen's list until [finder] is built and on screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  /// Opens goal setup the way the app does: from the hub's "Edit goal".
  Future<void> openSetup(WidgetTester tester) async {
    await pump(tester, const WeightHubScreen());
    await tester.tap(find.text('Edit goal'));
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  BodyweightEntry entry(int id, DateTime date, double kg) => BodyweightEntry(
    id: id,
    date: date,
    weightKg: kg,
    syncId: 'id-$id',
    updatedAt: date,
  );

  group('weekAgoReference', () {
    test('picks the newest reading at least a week older', () {
      final list = [
        entry(4, DateTime(2026, 12, 4), 70.2),
        entry(3, DateTime(2026, 12, 1), 70.4),
        entry(2, DateTime(2026, 11, 27), 70.5),
        entry(1, DateTime(2026, 11, 20), 70.8),
      ];
      expect(weekAgoReference(list)?.id, 2);
    });

    test('falls back to the oldest reading, and needs two', () {
      final list = [
        entry(2, DateTime(2026, 12, 4), 70.2),
        entry(1, DateTime(2026, 12, 2), 70.4),
      ];
      expect(weekAgoReference(list)?.id, 1);
      expect(weekAgoReference(list.take(1).toList()), isNull);
    });
  });

  test('verdict colours are meaning tokens only', () {
    const c = AppColors.dark;
    final allowed = {c.success, c.gold, c.danger, c.textMuted};
    for (final v in WeightGoalVerdict.values) {
      expect(
        allowed,
        contains(WeightGoalStatusStyle.of(v, c).color),
        reason: '$v',
      );
    }
    expect(
      WeightGoalStatusStyle.of(WeightGoalVerdict.onTrack, c).color,
      c.success,
    );
    expect(
      WeightGoalStatusStyle.of(WeightGoalVerdict.unsafe, c).color,
      c.danger,
    );
    expect(higherWeightIsBetter('lose'), isFalse);
    expect(higherWeightIsBetter('build'), isTrue);
    expect(higherWeightIsBetter('maintain'), isNull);
  });

  test('the weight wheel snaps to 0.1 kg inside its range', () {
    expect(snapToWeightWheel(70.25), 70.3);
    expect(snapToWeightWheel(5), kWeightWheelMinKg);
    expect(snapToWeightWheel(400), kWeightWheelMaxKg);
  });

  group('Weight hub', () {
    testWidgets('without a goal: empty state and Set goal opens setup', (
      tester,
    ) async {
      await pump(tester, const WeightHubScreen());
      expect(find.text('Set a weight goal'), findsOneWidget);
      expect(find.text('Edit goal'), findsNothing);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Set goal'));
      await tester.pumpAndSettle();
      expect(find.text('Set weight goal'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('shows the weight, the weekly change, the goal and the log', (
      tester,
    ) async {
      await seedPlan();
      await weighIn(7, 70.5, note: 'Before breakfast');
      await weighIn(0, 70.2);
      await pump(tester, const WeightHubScreen());

      expect(find.text('Weight goal'), findsOneWidget);
      expect(find.text('Edit goal'), findsOneWidget);
      expect(find.textContaining('70.2'), findsWidgets);
      // Down on a cut is good: green.
      final delta = tester.widget<Text>(find.text('▼ 0.3 kg'));
      expect(delta.style?.color, AppColors.dark.success);
      expect(find.text('vs last week'), findsOneWidget);
      expect(find.text('Goal'), findsWidgets);
      expect(find.text('66.0 kg'), findsOneWidget);
      expect(find.text('Before breakfast'), findsOneWidget);
      expect(find.byType(WeighInRow), findsNWidgets(2));
      expect(find.widgetWithText(PrimaryButton, 'Log weight'), findsOneWidget);
      // Exactly one white button.
      expect(find.byType(PrimaryButton), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the range control switches the chart window', (tester) async {
      await seedPlan();
      await weighIn(40, 71.4);
      await weighIn(7, 70.5);
      await weighIn(0, 70.2);
      await pump(tester, const WeightHubScreen());

      expect(find.text('Dashed line: your planned pace'), findsOneWidget);
      await tester.tap(find.text('1M'));
      await tester.pumpAndSettle();
      expect(find.byType(Segmented<WeightRange>), findsOneWidget);
      expect(
        tester
            .widget<Segmented<WeightRange>>(find.byType(Segmented<WeightRange>))
            .selected,
        WeightRange.month,
      );
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('delete asks first, then removes a weigh-in', (tester) async {
      await seedPlan();
      await weighIn(7, 70.5);
      await weighIn(0, 70.2);
      await pump(tester, const WeightHubScreen());

      await scrollTo(tester, find.byTooltip('Delete weigh-in').last);
      await tester.tap(find.byTooltip('Delete weigh-in').first);
      await tester.pumpAndSettle();
      expect(find.text('Delete weigh-in?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await db.bodyweightDao.getRecentBodyweights(30), hasLength(2));

      await tester.tap(find.byTooltip('Delete weigh-in').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      final left = await db.bodyweightDao.getRecentBodyweights(30);
      expect(left.map((e) => e.weightKg), [70.5]);
      await unmount(tester);
    });

    testWidgets('Log weight saves the wheel value and shows the verdict', (
      tester,
    ) async {
      await seedPlan();
      await weighIn(7, 70.5);
      await pump(tester, const WeightHubScreen());

      await tester.tap(find.widgetWithText(PrimaryButton, 'Log weight'));
      await tester.pumpAndSettle();
      expect(find.text('Log weigh-in'), findsOneWidget);
      // The wheel starts at the last reading.
      expect(
        find.descendant(
          of: find.byType(AppSheet),
          matching: find.text('70.5 kg'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Weigh-in saved'), findsOneWidget);

      final saved = await db.bodyweightDao.getRecentBodyweights(30);
      expect(saved, hasLength(2));
      expect(saved.every((e) => e.weightKg == 70.5), isTrue);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.text('Weigh-in saved'), findsNothing);
      await unmount(tester);
    });
  });

  group('Goal setup', () {
    testWidgets('Custom cadence shows the 10 days it will save', (
      tester,
    ) async {
      // Regression: tapping Custom set the cadence to 10 days while the
      // field kept showing the previous preset (7).
      await seedPlan();
      await openSetup(tester);

      await scrollTo(tester, find.text('Custom'));
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.widgetWithText(LabeledField, 'Days between weigh-ins'),
          matching: find.byType(TextField),
        ),
      );
      expect(field.controller!.text, '10');
      await unmount(tester);
    });

    testWidgets('Save anyway on a risky pace saves after confirming', (
      tester,
    ) async {
      // Regression: the warning's "Save anyway" asked for confirmation and
      // then dropped the answer, so nothing was saved.
      await seedPlan(target: 60); // 10 kg in 6 weeks: not recommended
      await openSetup(tester);

      await scrollTo(tester, find.widgetWithText(TextAction, 'Save anyway'));
      expect(find.text('Not recommended'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextAction, 'Save anyway'));
      await tester.pumpAndSettle();
      expect(find.text('Save this pace anyway?'), findsOneWidget);
      await tester.tap(find.text('Save anyway').last);
      await tester.pumpAndSettle();

      final profile = await db.userProfileDao.getProfile();
      expect(profile!.targetWeightKg, 60);
      // The plan restarts today.
      final start = profile.planStartDate!;
      expect(DateTime.now().difference(start).inMinutes, lessThan(5));
      await unmount(tester);
    });

    testWidgets('waits for the latest weigh-in before filling the form', (
      tester,
    ) async {
      // Regression (#18): the form read the latest weigh-in once, before it
      // had loaded, and fell back to the plan's start weight (70 kg).
      await seedPlan();
      final latest = StreamController<BodyweightEntry?>();
      addTearDown(latest.close);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            latestBodyweightProvider.overrideWith((ref) => latest.stream),
          ],
          child: MaterialApp(
            theme: AppThemeData.dark(),
            home: const WeightGoalSetupScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Save goal'), findsNothing);

      latest.add(entry(1, daysAgo(0), 68.4));
      await tester.pumpAndSettle();
      expect(find.text('68.4 kg'), findsOneWidget);
      expect(find.text('70.0 kg'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a goal saved without age and height asks for them', (
      tester,
    ) async {
      // Regression (#19): the goal was saved but never shown, because the
      // plan needs age and height, and nothing said so.
      await db.userProfileDao.upsertProfile(
        UserProfilesCompanion(
          name: const Value(''),
          gender: const Value('male'),
          weightKg: const Value(70),
          targetWeightKg: const Value(66),
          fitnessGoal: const Value('lose'),
          activityLevel: const Value('moderate'),
          planStartDate: Value(daysAgo(3)),
          planStartWeightKg: const Value(70),
          planTargetDate: Value(daysAgo(3).add(const Duration(days: 84))),
          weighInIntervalDays: const Value(14),
          weighInRemindersEnabled: const Value(false),
        ),
      );

      await pump(tester, const WeightHubScreen());
      expect(find.text('Finish your weight goal'), findsOneWidget);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add details'));
      await tester.pumpAndSettle();

      // Setup keeps the saved goal and asks for the missing details.
      expect(find.text('About you'), findsOneWidget);
      expect(find.text('66.0 kg'), findsOneWidget);
      expect(find.text('Every 2 weeks'), findsOneWidget);
      PrimaryButton save() =>
          tester.widget(find.widgetWithText(PrimaryButton, 'Save goal'));
      expect(save().onPressed, isNull);

      for (final label in ['Age', 'Height']) {
        await tester.tap(
          find.descendant(
            of: find.widgetWithText(LabeledField, label),
            matching: find.byType(ValueField),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
        await tester.pumpAndSettle();
      }
      expect(find.text('25 yrs'), findsOneWidget);
      expect(find.text('170 cm'), findsOneWidget);
      expect(save().onPressed, isNotNull);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Save goal'));
      await tester.pumpAndSettle();
      final profile = await db.userProfileDao.getProfile();
      expect(profile!.age, 25);
      expect(profile.heightCm, 170);
      expect(profile.weighInIntervalDays, 14);
      expect(find.text('Finish your weight goal'), findsNothing);
      expect(find.text('Log weight'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the readout shows calories and macros as stat blocks', (
      tester,
    ) async {
      await seedPlan();
      await openSetup(tester);
      expect(find.text('Set weight goal'), findsOneWidget);
      await scrollTo(tester, find.text('Protein'));
      expect(find.text('Daily calories'), findsOneWidget);
      expect(find.text('Protein'), findsOneWidget);
      expect(find.text('Carbs'), findsOneWidget);
      expect(find.text('Fat'), findsOneWidget);
      expect(find.byType(PrimaryButton), findsOneWidget);
      await unmount(tester);
    });
  });
}

class _FakeNotifications extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> cancel(int id) async {}
}
