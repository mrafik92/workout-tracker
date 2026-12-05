import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/weight_goal_providers.dart';
import 'package:workout_tracker/screens/weight/weight_hub_screen.dart';
import 'package:workout_tracker/screens/weight/widgets/weight_hub_cards.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Fasting in the Weight hub (fasting spec §6.5, ticket F6): the goal card's
/// today target, week row and projected date; hollow fasted points and
/// fast-day ticks on the trend chart; "Fasted 22 h" in the log; the weigh-in
/// sheet's fasted line and its override; and, with the flag off, the hub
/// exactly as before. In dark and light, with reduced motion.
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

  final now = DateTime.now();
  DateTime daysAgo(int d, [int hour = 8]) =>
      DateTime(now.year, now.month, now.day - d, hour);

  Future<void> seedPlan() => db.userProfileDao.upsertProfile(
    UserProfilesCompanion(
      name: const Value(''),
      gender: const Value('male'),
      age: const Value(25),
      heightCm: const Value(178),
      weightKg: const Value(84),
      targetWeightKg: const Value(78),
      fitnessGoal: const Value('lose'),
      activityLevel: const Value('moderate'),
      weeklyRateKg: const Value(0.5),
      planStartDate: Value(daysAgo(21, 0)),
      planStartWeightKg: const Value(84),
      planTargetDate: Value(daysAgo(21, 0).add(const Duration(days: 84))),
      weighInIntervalDays: const Value(7),
      weighInRemindersEnabled: const Value(false),
    ),
  );

  Future<int> weighIn(DateTime at, double kg, {String? note}) =>
      db.bodyweightDao.insertBodyweight(
        BodyweightEntriesCompanion(
          date: Value(at),
          weightKg: Value(kg),
          notes: Value(note),
        ),
      );

  /// Monday and Thursday are 500 kcal fast days, since the plan started.
  Future<void> seedSchedule({String mode = 'rebank'}) =>
      db.userProfileDao.saveFastingSchedule(
        FastingScheduleColumns(
          protocol: '16_8',
          fastDaysMask: 0x9,
          fastDayType: 'modified',
          fastDayKcal: 500,
          calorieMode: mode,
        ),
        now: daysAgo(21, 0),
      );

  /// A 22 h fast that ended at [end].
  Future<void> seedFast(DateTime end) async {
    final id = await db.fastingDao.startFast(
      startedAt: end.subtract(const Duration(hours: 22)),
      targetMinutes: 20 * 60,
      protocol: '20_4',
    );
    await db.fastingDao.endFast(id, end);
  }

  /// Weigh-ins three weeks, two weeks and a week ago, and one this morning
  /// right after a 22 h fast (fasted).
  Future<void> seedWeighIns() async {
    await weighIn(daysAgo(14, 14), 83.4);
    await weighIn(daysAgo(7, 14), 82.9);
    final today = daysAgo(0, 0).add(const Duration(minutes: 30));
    await seedFast(today);
    await weighIn(today, 81.6, note: 'After the long fast');
  }

  for (final dark in [true, false]) {
    final colors = dark ? AppColors.dark : AppColors.light;
    final themeName = dark ? 'dark' : 'light';

    Future<void> pump(
      WidgetTester tester, {
      required bool flagOn,
      Widget home = const WeightHubScreen(),
    }) async {
      SharedPreferences.setMockInitialValues({
        AppFeature.fasting.prefsKey: flagOn,
      });
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: dark ? AppThemeData.dark() : AppThemeData.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    ProviderContainer container(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(WeightHubScreen)));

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

    LineChartData chart(WidgetTester tester) =>
        tester.widget<LineChart>(find.byType(LineChart)).data;

    group('Weight hub with fasting ($themeName)', () {
      testWidgets('goal card in rebank mode: today and the week row', (
        tester,
      ) async {
        await seedPlan();
        await seedSchedule();
        await seedWeighIns();
        await pump(tester, flagOn: true);

        final progress = container(tester).read(weightGoalProgressProvider);
        final week = progress.weekTargets!;
        final today = progress.todayTarget!;
        expect(week, hasLength(7));
        expect(week.where((d) => d.isFastDay), hasLength(2));
        expect(progress.projectedGoalDate, isNull);

        final card = find.byType(FastingWeekTargets);
        expect(card, findsOneWidget);
        final kcal = '${NumberFormat('#,##0').format(today.kcal.round())} kcal';
        expect(
          find.descendant(of: card, matching: find.text(kcal)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.text(today.isFastDay ? 'Today · fast day' : 'Today'),
          ),
          findsOneWidget,
        );

        // Two texts up top, then a day name and its value for each day.
        final texts = tester
            .widgetList<Text>(
              find.descendant(of: card, matching: find.byType(Text)),
            )
            .toList();
        expect(texts, hasLength(2 + 14));
        for (var i = 0; i < 7; i++) {
          final d = week[i];
          final value = texts[2 + i * 2 + 1];
          expect(value.data, NumberFormat('#,##0').format(d.kcal.round()));
          final isToday = d.day == today.day;
          final expected = d.isFastDay
              ? colors.accent
              : isToday
              ? colors.text
              : colors.textMuted;
          expect(value.style?.color, expected, reason: 'day $i');
        }
        expect(find.textContaining('At this pace'), findsNothing);
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });

      testWidgets('goal card in extra mode: the projected goal date', (
        tester,
      ) async {
        await seedPlan();
        await seedSchedule(mode: 'extra');
        await seedWeighIns();
        await pump(tester, flagOn: true);

        final progress = container(tester).read(weightGoalProgressProvider);
        final projected = progress.projectedGoalDate;
        expect(projected, isNotNull);
        final plan = container(tester).read(weightGoalPlanProvider)!;
        // Extra deficit reaches the goal before the user's own date, which
        // stays as it is.
        expect(projected!.isBefore(plan.targetDate), isTrue);
        final format = projected.year == DateTime.now().year
            ? 'd MMM'
            : 'd MMM y';
        expect(
          find.text('At this pace: ${DateFormat(format).format(projected)}'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'By ${DateFormat('d MMM y').format(plan.targetDate)}',
          ),
          findsOneWidget,
        );
        // Eating days stay at the plan's target in extra mode.
        final week = progress.weekTargets!;
        final eating = week.where((d) => !d.isFastDay).map((d) => d.kcal);
        expect(eating.toSet(), hasLength(1));
        expect(find.byType(FastingWeekTargets), findsOneWidget);
        await unmount(tester);
      });

      testWidgets('fasted points are hollow and fast days are axis ticks', (
        tester,
      ) async {
        await seedPlan();
        await seedSchedule();
        await seedWeighIns();
        await pump(tester, flagOn: true);

        final progress = container(tester).read(weightGoalProgressProvider);
        expect(progress.chartPoints.any((p) => p.fasted), isTrue);
        expect(progress.fastDayMarkers, isNotEmpty);

        final data = chart(tester);
        // Plan (dashed), the weigh-ins, then the fast-day ticks.
        expect(data.lineBarsData, hasLength(3));
        final actual = data.lineBarsData[1];
        final dots = actual.dotData;
        expect(dots.show, isTrue);
        final last = actual.spots.last;
        expect(dots.checkToShowDot(last, actual), isTrue);
        final painter =
            dots.getDotPainter(last, 100, actual, actual.spots.length - 1)
                as FlDotCirclePainter;
        expect(painter.color, colors.surface);
        expect(painter.strokeColor, colors.accent);
        expect(painter.strokeWidth, greaterThan(0));
        // An unfasted reading draws no dot.
        expect(dots.checkToShowDot(actual.spots.first, actual), isFalse);

        final ticks = data.lineBarsData[2];
        final tickSpots = ticks.spots.where((s) => s.isNotNull()).toList();
        expect(tickSpots, hasLength(progress.fastDayMarkers.length));
        // Ticks sit on the x axis, in accent.
        expect(tickSpots.every((s) => s.y == data.minY), isTrue);
        expect(
          ticks.dotData.getDotPainter(tickSpots.first, 0, ticks, 0).mainColor,
          colors.accent,
        );

        // The 1M range shows them too.
        await tester.tap(find.text('1M'));
        await tester.pumpAndSettle();
        final month = chart(tester);
        expect(month.lineBarsData, hasLength(3));
        final monthActual = month.lineBarsData[1];
        expect(
          monthActual.dotData.checkToShowDot(
            monthActual.spots.last,
            monthActual,
          ),
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });

      testWidgets('log rows say "Fasted 22 h"', (tester) async {
        await seedPlan();
        await seedSchedule();
        await seedWeighIns();
        await pump(tester, flagOn: true);

        await scrollTo(tester, find.text('Fasted 22 h · After the long fast'));
        expect(find.text('Fasted 22 h · After the long fast'), findsOneWidget);
        await unmount(tester);
      });

      Future<void> openSheet(WidgetTester tester) async {
        await tester.tap(find.widgetWithText(PrimaryButton, 'Log weight'));
        await tester.pumpAndSettle();
        expect(find.text('Log weigh-in'), findsOneWidget);
      }

      /// A fast started 22 h ago and still running: a weigh-in now is
      /// fasted.
      Future<void> seedRunningFast() => db.fastingDao.startFast(
        startedAt: DateTime.now().subtract(const Duration(hours: 22)),
        targetMinutes: 24 * 60,
        protocol: '24h',
      );

      testWidgets('weigh-in sheet: the fasted line, left out by default', (
        tester,
      ) async {
        await seedPlan();
        await weighIn(daysAgo(14, 14), 83.4);
        await weighIn(daysAgo(3, 14), 82.9);
        await seedRunningFast();
        await pump(tester, flagOn: true);
        await openSheet(tester);

        expect(
          find.text('Fasted 22 h, so the trend leaves this out'),
          findsOneWidget,
        );
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.text('Weigh-in saved'), findsOneWidget);

        final saved = await db.bodyweightDao.getRecentBodyweights(30);
        saved.sort((a, b) => b.date.compareTo(a.date));
        expect(saved, hasLength(3));
        // The rule decides: no override stored.
        expect(saved.first.fastedOverride, isNull);
        // The verdict after saving accounts for the fast.
        expect(
          find.descendant(
            of: find.byType(AppSheet),
            matching: find.textContaining('came after a 22 h'),
          ),
          findsOneWidget,
        );
        await unmount(tester);
      });

      testWidgets('weigh-in sheet: the switch counts it in the trend', (
        tester,
      ) async {
        await seedPlan();
        await weighIn(daysAgo(14, 14), 83.4);
        await weighIn(daysAgo(3, 14), 82.9);
        await seedRunningFast();
        await pump(tester, flagOn: true);
        await openSheet(tester);

        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
        expect(
          find.text('Fasted 22 h, but the trend counts it'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();

        final saved = await db.bodyweightDao.getRecentBodyweights(30);
        saved.sort((a, b) => b.date.compareTo(a.date));
        expect(saved.first.fastedOverride, isFalse);
        expect(find.textContaining('came after a 22 h'), findsNothing);
        await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
        await tester.pumpAndSettle();

        // The hub honours it: the row has no fasted label.
        await scrollTo(
          tester,
          find.text(DateFormat('EEE, d MMM y').format(daysAgo(14))),
        );
        expect(find.textContaining('Fasted'), findsNothing);
        await unmount(tester);
      });

      testWidgets('weigh-in sheet: switching back leaves it to the rule', (
        tester,
      ) async {
        await seedPlan();
        await weighIn(daysAgo(3, 14), 82.9);
        await seedRunningFast();
        await pump(tester, flagOn: true);
        await openSheet(tester);

        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(
          find.text('Fasted 22 h, so the trend leaves this out'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();
        final saved = await db.bodyweightDao.getRecentBodyweights(30);
        saved.sort((a, b) => b.date.compareTo(a.date));
        expect(saved.first.fastedOverride, isNull);
        await unmount(tester);
      });

      testWidgets('weigh-in sheet: no line when the weigh-in is not fasted', (
        tester,
      ) async {
        await seedPlan();
        await seedSchedule();
        await weighIn(daysAgo(3, 14), 82.9);
        await pump(tester, flagOn: true);
        await openSheet(tester);
        expect(find.byType(Switch), findsNothing);
        expect(find.textContaining('trend leaves this out'), findsNothing);
        await unmount(tester);
      });

      testWidgets('flag off: the hub and sheet are exactly as before', (
        tester,
      ) async {
        await seedPlan();
        await weighIn(daysAgo(14, 14), 83.4);
        await weighIn(daysAgo(7, 14), 82.9);
        final today = daysAgo(0, 0).add(const Duration(minutes: 30));
        await weighIn(today, 81.6, note: 'After the long fast');

        // Baseline: no fasting data at all.
        await pump(tester, flagOn: false);
        final before = _snapshot(tester);
        await unmount(tester);

        // The same weigh-ins with fasting data behind them, flag off.
        await seedSchedule(mode: 'extra');
        await seedFast(today);
        await seedRunningFast();
        await pump(tester, flagOn: false);
        expect(
          container(tester).read(weightGoalFastingContextProvider),
          isNull,
        );
        expect(_snapshot(tester), before);
        expect(find.byType(FastingWeekTargets), findsNothing);
        expect(find.textContaining('At this pace'), findsNothing);
        expect(find.textContaining('Fasted'), findsNothing);
        expect(chart(tester).lineBarsData, hasLength(2));
        expect(chart(tester).lineBarsData[1].dotData.show, isFalse);

        await openSheet(tester);
        expect(find.byType(Switch), findsNothing);
        expect(find.textContaining('Fasted'), findsNothing);
        await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
        await tester.pumpAndSettle();
        final saved = await db.bodyweightDao.getRecentBodyweights(30);
        expect(saved.every((e) => e.fastedOverride == null), isTrue);
        expect(find.textContaining('came after a'), findsNothing);
        await unmount(tester);
      });
    });
  }

  test('fastedWeighInLabel names the reason', () {
    expect(
      fastedWeighInLabel(
        const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.timedFast,
          fastLength: Duration(hours: 22, minutes: 40),
        ),
      ),
      'Fasted 22 h',
    );
    expect(
      fastedWeighInLabel(
        const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.fastDay,
        ),
      ),
      'Fast day',
    );
    // An override keeps the rule's reason when there is one.
    expect(
      fastedWeighInLabel(
        const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.override,
          overridden: true,
        ),
        auto: const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.timedFast,
          fastLength: Duration(hours: 21),
        ),
      ),
      'Fasted 21 h',
    );
    expect(
      fastedWeighInLabel(
        const FastedWeighInCheck(
          fasted: true,
          reason: FastedWeighInReason.override,
          overridden: true,
        ),
      ),
      'Fasted',
    );
  });
}

/// Every text on screen and the chart's lines, to compare two renders.
List<Object?> _snapshot(WidgetTester tester) {
  final data = tester.widget<LineChart>(find.byType(LineChart)).data;
  return [
    for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
    for (final b in data.lineBarsData) [b.spots, b.dotData.show],
    data.minY,
    data.maxY,
  ];
}

class _FakeNotifications extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> cancel(int id) async {}
}
