import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/fasting/widgets/fasted_vs_fed_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_actions.dart';
import 'package:workout_tracker/providers/fasting_providers.dart';
import 'package:workout_tracker/screens/fasting/fasting_format.dart';
import 'package:workout_tracker/screens/fasting/fasting_plan_basis.dart';
import 'package:workout_tracker/screens/fasting/fasting_screen.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/utils/fasting_calculations.dart';
import 'package:workout_tracker/utils/weight_goal_calculations.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The Fasting screen and its sheets (fasting F4, spec §6.2 and §6.3), in
/// both themes with reduced motion on.
void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final n = DateTime.now();
    now = DateTime(n.year, n.month, n.day, n.hour, n.minute);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> pumpScreen(WidgetTester tester, ThemeData theme) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        // A fixed minute: no ticking timer in tests.
        fastingClockProvider.overrideWith((ref) => Stream.value(now)),
        fastingTimeSourceProvider.overrideWithValue(() => now),
      ],
    );
    await container
        .read(featureFlagsProvider.notifier)
        .setEnabled(AppFeature.fasting, true);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const FastingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> seedSchedule({
    FastingProtocol? protocol = FastingProtocol.sixteenEight,
    int mask = 0,
    FastDayType type = FastDayType.modified,
    int kcal = 500,
    FastingCalorieMode mode = FastingCalorieMode.rebank,
  }) async {
    final c = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    await c
        .read(fastingActionsProvider)
        .saveSchedule(
          FastingSchedule(
            protocol: protocol,
            startMinuteOfDay: 20 * 60,
            fastDaysMask: mask,
            fastDayType: mask == 0 ? null : type,
            fastDayKcal: kcal,
            calorieMode: mode,
          ),
          now: DateTime(2020),
        );
    c.dispose();
  }

  Future<int> seedFast({
    required Duration ago,
    Duration? length,
    int targetMinutes = 16 * 60,
  }) async {
    final start = now.subtract(ago);
    final id = await db.fastingDao.startFast(
      startedAt: start,
      targetMinutes: targetMinutes,
      protocol: '16_8',
    );
    if (length != null) await db.fastingDao.endFast(id, start.add(length));
    return id;
  }

  /// A lose plan at 0.5 kg/wk (70 → 66 kg over 8 weeks).
  Future<void> seedLosePlan() {
    final start = DateTime(now.year, now.month, now.day - 14);
    return db.userProfileDao.upsertProfile(
      UserProfilesCompanion(
        name: const Value(''),
        gender: const Value('male'),
        age: const Value(25),
        heightCm: const Value(170),
        weightKg: const Value(70),
        targetWeightKg: const Value(66),
        fitnessGoal: const Value('lose'),
        activityLevel: const Value('moderate'),
        weeklyRateKg: const Value(0.5),
        planStartDate: Value(start),
        planStartWeightKg: const Value(70),
        planTargetDate: Value(start.add(const Duration(days: 56))),
        weighInIntervalDays: const Value(7),
        weighInRemindersEnabled: const Value(false),
      ),
    );
  }

  for (final (name, theme) in [
    ('dark', AppThemeData.dark()),
    ('light', AppThemeData.light()),
  ]) {
    group('$name theme', () {
      testWidgets('empty state before any schedule', (tester) async {
        await pumpScreen(tester, theme);
        expect(find.text('Track your fasts'), findsOneWidget);
        expect(
          find.text(
            'Timed fasts and fast days feed your calorie targets and '
            'weigh-in trend.',
          ),
          findsOneWidget,
        );
        expect(find.widgetWithText(PrimaryButton, 'Set up fasting'), findsOne);
        expect(find.text('Schedule'), findsNothing);
        expect(find.byType(RingTimer), findsNothing);
        await unmount(tester);
      });

      testWidgets('a running fast shows the ring and "End fast"', (
        tester,
      ) async {
        await seedSchedule();
        await seedFast(ago: const Duration(hours: 14, minutes: 20));
        await pumpScreen(tester, theme);

        expect(find.text('14:20'), findsOneWidget);
        expect(find.text('of 16 h'), findsOneWidget);
        expect(find.text('Fasting'), findsWidgets);
        expect(find.text('1 h 40 m to go'), findsOneWidget);
        expect(find.textContaining('Started '), findsOneWidget);
        expect(find.byType(PrimaryButton), findsOneWidget);
        expect(find.widgetWithText(PrimaryButton, 'End fast'), findsOne);
        final ring = tester.widget<RingTimer>(find.byType(RingTimer));
        expect(ring.complete, isFalse);
        expect(ring.progress, closeTo(860 / 960, 0.001));
        expect(find.text('Schedule'), findsOneWidget);
        // F7's tile in the stats row, with no sessions logged.
        expect(find.text(FastedVsFedTile.notEnoughText), findsOneWidget);
        await unmount(tester);
      });

      testWidgets('target reached turns the ring green', (tester) async {
        await seedSchedule();
        await seedFast(ago: const Duration(hours: 16, minutes: 5));
        await pumpScreen(tester, theme);

        expect(find.text('16:05'), findsOneWidget);
        expect(find.text('Goal reached'), findsOneWidget);
        expect(find.text('Keep going or end it'), findsOneWidget);
        final ring = tester.widget<RingTimer>(find.byType(RingTimer));
        expect(ring.complete, isTrue);
        expect(ring.progress, 1);
        await unmount(tester);
      });

      testWidgets('ending a fast saves it through the end sheet', (
        tester,
      ) async {
        await seedSchedule();
        final id = await seedFast(ago: const Duration(hours: 16, minutes: 5));
        await pumpScreen(tester, theme);

        await tester.tap(find.widgetWithText(PrimaryButton, 'End fast'));
        await tester.pumpAndSettle();
        expect(find.text('Ended at'), findsOneWidget);
        await tester.tap(find.widgetWithText(PrimaryButton, 'End fast').last);
        await tester.pumpAndSettle();

        final row = (await db.fastingDao.getFast(id))!;
        expect(row.endedAt, isNotNull);
        expect(find.widgetWithText(PrimaryButton, 'Start fast'), findsOne);
        await unmount(tester);
      });

      testWidgets('editing the start time moves the fast', (tester) async {
        await seedSchedule();
        final id = await seedFast(ago: const Duration(hours: 14, minutes: 20));
        final before = (await db.fastingDao.getFast(id))!.startedAt;
        await pumpScreen(tester, theme);

        await tester.tap(find.textContaining('Started '));
        await tester.pumpAndSettle();
        expect(find.text('Edit fast'), findsOneWidget);

        await tester.tap(find.byType(ValueField).first);
        await tester.pumpAndSettle();
        // The wheel: day, hour, minute. One hour later, or earlier when a
        // step up would wrap the hour from 23 to 00.
        final step = before.hour == 23 ? -1 : 1;
        await tester.drag(
          find.byType(ListWheelScrollView).at(1),
          Offset(0, -44.0 * step),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();

        final row = (await db.fastingDao.getFast(id))!;
        expect(row.startedAt, before.add(Duration(hours: step)));
        expect(row.endedAt, isNull);
        expect(find.text(step == 1 ? '13:20' : '15:20'), findsOneWidget);
        await unmount(tester);
      });

      testWidgets('deleting a fast asks first', (tester) async {
        await seedSchedule();
        final id = await seedFast(
          ago: const Duration(days: 1, hours: 2),
          length: const Duration(hours: 16, minutes: 5),
        );
        await pumpScreen(tester, theme);

        final row = find.text('16 h 05 m of 16 h');
        await scrollTo(tester, row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete fast'));
        await tester.tap(find.text('Delete fast'));
        await tester.pumpAndSettle();
        expect(find.text('Delete this fast?'), findsOneWidget);

        // Cancel keeps it.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(await db.fastingDao.getFast(id), isNotNull);

        await tester.tap(find.text('Delete fast'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(await db.fastingDao.getFast(id), isNull);
        expect(find.text('16 h 05 m of 16 h'), findsNothing);
        await unmount(tester);
      });

      testWidgets('setup saves a timed fast and fast days', (tester) async {
        await pumpScreen(tester, theme);
        await tester.tap(find.widgetWithText(PrimaryButton, 'Set up fasting'));
        await tester.pumpAndSettle();
        expect(find.text('Fasting schedule'), findsOneWidget);
        expect(find.textContaining("Fasting isn't for everyone."), findsOne);

        await tester.tap(find.text('18:6'));
        final weekday = find.descendant(
          of: find.byType(Choice),
          matching: find.byType(Text),
        );
        await tester.tap(weekday.at(0)); // Monday
        await tester.tap(weekday.at(3)); // Thursday
        await tester.pumpAndSettle();
        expect(find.text('Fast day type'), findsOneWidget);
        final plus = find.byIcon(Icons.add_rounded);
        await tester.ensureVisible(plus);
        await tester.tap(plus);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();

        final s = (await db.userProfileDao.getFastingSchedule())!;
        expect(s.protocol, '18_6');
        expect(s.startMinuteOfDay, 20 * 60);
        expect(s.fastDaysMask, 0x09);
        expect(s.fastDayType, 'modified');
        expect(s.fastDayKcal, 550);
        expect(s.remindersEnabled, isTrue);
        // The screen leaves its empty state.
        expect(find.text('Track your fasts'), findsNothing);
        expect(find.widgetWithText(PrimaryButton, 'Start fast'), findsOne);
        await unmount(tester);
      });

      testWidgets('extra mode previews the pace with its warning', (
        tester,
      ) async {
        await seedLosePlan();
        await seedSchedule(mask: 0x09);
        await pumpScreen(tester, theme);

        await tester.tap(find.text('Schedule'));
        await tester.pumpAndSettle();
        final basis = container.read(fastingPlanBasisProvider)!;
        expect(basis.isLose, isTrue);

        // Re-bank first: eating days carry the fast days' calories.
        final eating = FastingCalculations.dayTargets(
          weekStart: DateTime(2026, 12, 7),
          baseKcal: basis.baseKcal,
          schedule: const FastingSchedule(
            protocol: FastingProtocol.sixteenEight,
            fastDaysMask: 0x09,
            fastDayType: FastDayType.modified,
            fastDayKcal: 500,
          ),
          days: const [],
          mode: FastingCalorieMode.rebank,
          goalDirection: 'lose',
          now: DateTime(2026, 12, 7),
        ).firstWhere((d) => !d.isFastDay).kcal;
        expect(
          find.text('Eating days ${kcal(eating)} kcal · Fast days 500 kcal'),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Extra deficit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Extra deficit'));
        await tester.pumpAndSettle();

        final effective =
            basis.plannedRateKg + 2 * (basis.baseKcal - 500) / 7700;
        expect(
          find.text(
            'Pace ${basis.plannedRateKg.toStringAsFixed(2)} → '
            '${effective.toStringAsFixed(2)} kg/wk',
          ),
          findsOneWidget,
        );
        final level = WeightGoalCalculations.paceWarningFor('lose', effective);
        expect(level, isNotNull);
        final warning = find.textContaining(
          level == 'danger' ? 'Not recommended.' : 'Heads up.',
        );
        expect(warning, findsOneWidget);
        final c = theme.extension<AppColors>()!;
        expect(
          tester.widget<Text>(warning).style?.color,
          level == 'danger' ? c.danger : c.gold,
        );

        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();
        final s = (await db.userProfileDao.getFastingSchedule())!;
        expect(s.calorieMode, 'extra');
        await unmount(tester);
      });

      testWidgets('a fast day can be logged as broken', (tester) async {
        // Every weekday is a water day, so today is one.
        await seedSchedule(protocol: null, mask: 0x7f, type: FastDayType.water);
        await pumpScreen(tester, theme);

        expect(find.text('Fast day'), findsOneWidget);
        await tester.tap(find.text('I broke it'));
        await tester.pumpAndSettle();
        final row = (await db.fastingDao.getFastingDay(now))!;
        expect(row.status, 'broken');
        expect(row.type, 'water');
        expect(find.text('Mark as done'), findsOneWidget);
        await unmount(tester);
      });
    });
  }
}
