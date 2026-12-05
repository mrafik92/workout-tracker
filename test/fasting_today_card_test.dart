import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_actions.dart';
import 'package:workout_tracker/providers/fasting_providers.dart';
import 'package:workout_tracker/screens/fasting/fasting_screen.dart';
import 'package:workout_tracker/screens/home/home_screen.dart';
import 'package:workout_tracker/screens/home/widgets/fasting_card.dart';
import 'package:workout_tracker/screens/records/personal_records_screen.dart';
import 'package:workout_tracker/screens/settings/settings_screen.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Fasting F5 (spec §6.1, §6.4): the Today card in its four states, its
/// start / stop / fast-day actions and its position, the Progress → Goals
/// section, the Hub row, and that with the flag off none of it shows. Both
/// themes, reduced motion on.
///
/// None of these screens call the notifications plugin (F8 follows the
/// data from `main.dart`), so no fake notifications platform is needed.
void main() {
  late AppDatabase db;
  late DateTime now;

  /// What the fasting clock reads each time it is (re)subscribed.
  late DateTime Function() clock;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final n = DateTime.now();
    now = DateTime(n.year, n.month, n.day, n.hour, n.minute);
    clock = () => now;
  });

  tearDown(() => db.close());

  /// Pumps [home] with the flag set to [fasting]. The view is tall so every
  /// Today section is built (the list is lazy) and positions can be read.
  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    required ThemeData theme,
    bool fasting = true,
    double height = 6000,
  }) async {
    tester.view.physicalSize = Size(1080, height);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        // A fixed minute: no ticking timer in tests.
        fastingClockProvider.overrideWith((ref) => Stream.value(clock())),
        fastingTimeSourceProvider.overrideWithValue(() => clock()),
      ],
    );
    addTearDown(container.dispose);
    if (fasting) {
      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, true);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Widget today() => const Scaffold(body: HomeScreen());

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  Future<void> seedSchedule({
    FastingProtocol? protocol = FastingProtocol.sixteenEight,
    int mask = 0,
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
            fastDayType: mask == 0 ? null : FastDayType.modified,
            fastDayKcal: 500,
          ),
          now: DateTime(2020),
        );
    c.dispose();
  }

  /// Today as the only planned fast day.
  int todayMask() => 1 << (now.weekday - DateTime.monday);

  /// A 16 h 30 m fast that ended at noon [daysAgo] days ago.
  Future<void> seedFinished(int daysAgo) async {
    final end = DateTime(now.year, now.month, now.day - daysAgo, 12);
    final id = await db.fastingDao.startFast(
      startedAt: end.subtract(const Duration(hours: 16, minutes: 30)),
      targetMinutes: 16 * 60,
      protocol: '16_8',
    );
    await db.fastingDao.endFast(id, end);
  }

  Future<int> seedFast({required Duration ago}) async {
    final start = now.subtract(ago);
    final id = await db.fastingDao.startFast(
      startedAt: start,
      targetMinutes: 16 * 60,
      protocol: '16_8',
    );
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

  /// An active program, so Today uses the dashboard layout.
  Future<void> seedProgram() => db
      .into(db.programs)
      .insert(
        ProgramsCompanion.insert(
          id: const Value(1),
          name: 'P',
          status: const Value(0),
        ),
      );

  RoundAction roundAction(WidgetTester tester) => tester.widget<RoundAction>(
    find.descendant(
      of: find.byType(FastingCard),
      matching: find.byType(RoundAction),
    ),
  );

  RingTimer ring(WidgetTester tester) => tester.widget<RingTimer>(
    find.descendant(
      of: find.byType(FastingCard),
      matching: find.byType(RingTimer),
    ),
  );

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  /// The section labels on screen, top to bottom.
  List<String> labels(WidgetTester tester) {
    final ordered = [
      for (final e in find.byType(GroupLabel).evaluate())
        (
          (e.widget as GroupLabel).label,
          (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
        ),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final l in ordered) l.$1];
  }

  for (final (name, theme) in [
    ('dark', AppThemeData.dark()),
    ('light', AppThemeData.light()),
  ]) {
    group('$name theme', () {
      group('Today card', () {
        testWidgets('running: ring, time, target and a stop action', (
          tester,
        ) async {
          await seedSchedule();
          await seedFast(ago: const Duration(hours: 14, minutes: 20));
          await pump(tester, today(), theme: theme);

          expect(find.text('FASTING'), findsOneWidget);
          expect(find.text('14:20'), findsOneWidget);
          expect(find.textContaining('of 16 h · ends '), findsOneWidget);
          final r = ring(tester);
          expect(r.complete, isFalse);
          expect(r.progress, closeTo(860 / 960, 0.001));
          final action = roundAction(tester);
          expect(action.label, 'End fast');
          expect(action.icon, Icons.stop_rounded);
          expect(action.state, RoundActionState.active);
          expect(tester.takeException(), isNull);
          await unmount(tester);
        });

        testWidgets('target reached: full green ring, done-look stop', (
          tester,
        ) async {
          await seedSchedule();
          await seedFast(ago: const Duration(hours: 16, minutes: 5));
          await pump(tester, today(), theme: theme);

          expect(find.text('16:05'), findsOneWidget);
          expect(find.text('Goal reached · keep going or end'), findsOne);
          expect(ring(tester).complete, isTrue);
          expect(ring(tester).progress, 1);
          final action = roundAction(tester);
          expect(action.label, 'End fast');
          expect(action.state, RoundActionState.done);
          await unmount(tester);
        });

        testWidgets('eating: next fast, and the play action', (tester) async {
          await seedSchedule();
          await pump(tester, today(), theme: theme);

          expect(find.text('Eating'), findsOneWidget);
          expect(find.textContaining('Next fast 20:00'), findsOneWidget);
          expect(find.textContaining('kcal today'), findsNothing);
          expect(ring(tester).progress, 0);
          final action = roundAction(tester);
          expect(action.label, 'Start fast');
          expect(action.icon, Icons.play_arrow_rounded);
          expect(action.state, RoundActionState.idle);
          await unmount(tester);
        });

        testWidgets('eating with a weight plan shows today\'s kcal', (
          tester,
        ) async {
          await seedLosePlan();
          await seedSchedule();
          await pump(tester, today(), theme: theme);

          expect(
            find.textContaining(
              RegExp(r'^Next fast 20:00.* · [\d,]+ kcal today$'),
            ),
            findsOneWidget,
          );
          await unmount(tester);
        });

        testWidgets('fast day: kcal, check to log done, again for broken', (
          tester,
        ) async {
          await seedSchedule(protocol: null, mask: todayMask());
          await pump(tester, today(), theme: theme);

          expect(find.text('Fast day'), findsOneWidget);
          expect(find.text('500 kcal today'), findsOneWidget);
          expect(find.byIcon(Icons.no_meals_outlined), findsOneWidget);
          expect(find.text('0 / 1 this week'), findsOneWidget);
          var action = roundAction(tester);
          expect(action.label, 'Log fast day as done');
          expect(action.state, RoundActionState.idle);

          await tester.tap(find.byTooltip('Log fast day as done'));
          await tester.pumpAndSettle();
          var row = await db.fastingDao.getFastingDay(now);
          expect(row?.status, FastDayStatus.done.dbValue);
          action = roundAction(tester);
          expect(action.state, RoundActionState.done);
          expect(action.label, 'Mark fast day as broken');
          expect(find.text('1 / 1 this week'), findsOneWidget);

          await tester.tap(find.byTooltip('Mark fast day as broken'));
          await tester.pumpAndSettle();
          row = await db.fastingDao.getFastingDay(now);
          expect(row?.status, FastDayStatus.broken.dbValue);
          // A broken fast day is an eating day, and the card says why.
          expect(find.text('Eating'), findsOneWidget);
          expect(
            find.textContaining('Fast day logged as broken'),
            findsOneWidget,
          );
          await unmount(tester);
        });

        testWidgets('play starts the default protocol now', (tester) async {
          await seedSchedule(protocol: FastingProtocol.eighteenSix);
          await pump(tester, today(), theme: theme);
          // The fast starts at the real time, after the pinned minute. The
          // card reads the time afresh when the new fast arrives, so it shows
          // at once without waiting for the next minute tick.
          clock = DateTime.now;

          await tester.tap(find.byTooltip('Start fast'));
          await tester.pumpAndSettle();
          final open = await db.fastingDao.getOpenFast();
          expect(open, isNotNull);
          expect(open!.targetMinutes, 18 * 60);
          expect(open.protocol, '18_6');
          expect(find.text('0:00'), findsOneWidget);
          expect(find.textContaining('of 18 h · ends '), findsOneWidget);
          await unmount(tester);
        });

        testWidgets('stop opens the end sheet, which ends the fast', (
          tester,
        ) async {
          await seedSchedule();
          final id = await seedFast(ago: const Duration(hours: 14));
          await pump(tester, today(), theme: theme);

          await tester.tap(find.byTooltip('End fast'));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(PrimaryButton, 'End fast'), findsOne);
          await tester.tap(find.widgetWithText(PrimaryButton, 'End fast'));
          await tester.pumpAndSettle();

          final row = await db.fastingDao.getFast(id);
          expect(row!.endedAt, isNotNull);
          expect(find.text('Eating'), findsOneWidget);
          await unmount(tester);
        });

        testWidgets('a day streak shows top right', (tester) async {
          await seedSchedule();
          await seedFinished(2);
          await seedFinished(1);
          await pump(tester, today(), theme: theme);

          expect(find.text('Streak 2'), findsOneWidget);
          await unmount(tester);
        });

        testWidgets('tapping the card opens the Fasting screen', (
          tester,
        ) async {
          await seedSchedule();
          await pump(tester, today(), theme: theme);

          await tester.tap(find.text('Eating'));
          await tester.pumpAndSettle();
          expect(find.byType(FastingScreen), findsOneWidget);
          await unmount(tester);
        });

        testWidgets('no schedule: no card, even with the flag on', (
          tester,
        ) async {
          await pump(tester, today(), theme: theme);
          expect(find.text('FASTING'), findsNothing);
          expect(find.byType(FastingCard), findsNothing);
          await unmount(tester);
        });
      });

      group('Today position', () {
        testWidgets('program: first while fasting, above the next workout', (
          tester,
        ) async {
          await seedProgram();
          await seedSchedule();
          await seedFast(ago: const Duration(hours: 2));
          await pump(tester, today(), theme: theme);

          final order = labels(tester);
          expect(order.first, 'Fasting');
          expect(
            order.indexOf('Fasting'),
            lessThan(order.indexOf('This week')),
          );
          expect(top(tester, 'FASTING'), lessThan(top(tester, 'THIS WEEK')));
          await unmount(tester);
        });

        testWidgets('program: after "This week" otherwise', (tester) async {
          await seedProgram();
          await seedSchedule();
          await pump(tester, today(), theme: theme);

          final order = labels(tester);
          expect(order.indexOf('Fasting'), order.indexOf('This week') + 1);
          await unmount(tester);
        });

        testWidgets('no program: first while fasting', (tester) async {
          await seedSchedule();
          await seedFast(ago: const Duration(hours: 2));
          await pump(tester, today(), theme: theme);

          final order = labels(tester);
          expect(order.first, 'Fasting');
          expect(order[1], 'Program');
          await unmount(tester);
        });

        testWidgets('no program: after the program card otherwise', (
          tester,
        ) async {
          await seedSchedule(protocol: null, mask: todayMask());
          await pump(tester, today(), theme: theme);

          final order = labels(tester);
          expect(order.indexOf('Fasting'), order.indexOf('Program') + 1);
          await unmount(tester);
        });
      });

      group('flag off', () {
        for (final withProgram in [false, true]) {
          testWidgets(
            'Today is unchanged (${withProgram ? 'program' : 'no program'})',
            (tester) async {
              if (withProgram) await seedProgram();
              await pump(tester, today(), theme: theme, fasting: false);
              final before = labels(tester);
              await unmount(tester);

              // The same Today with fasting data but the flag off.
              await seedSchedule();
              await seedFast(ago: const Duration(hours: 2));
              await pump(tester, today(), theme: theme, fasting: false);
              expect(labels(tester), before);
              expect(find.byType(FastingCard), findsNothing);
              await unmount(tester);
            },
          );
        }

        testWidgets('Progress and Hub are unchanged', (tester) async {
          await pump(
            tester,
            const PersonalRecordsScreen(),
            theme: theme,
            fasting: false,
          );
          final progressBefore = labels(tester);
          await unmount(tester);
          await pump(
            tester,
            const SettingsScreen(),
            theme: theme,
            fasting: false,
          );
          final hubBefore = tester
              .widgetList<ListRow>(find.byType(ListRow))
              .map((r) => r.title)
              .toList();
          await unmount(tester);

          await seedSchedule();
          await pump(
            tester,
            const PersonalRecordsScreen(),
            theme: theme,
            fasting: false,
          );
          expect(labels(tester), progressBefore);
          expect(find.byType(GoalsFastingSection), findsNothing);
          await unmount(tester);
          await pump(
            tester,
            const SettingsScreen(),
            theme: theme,
            fasting: false,
          );
          expect(
            tester
                .widgetList<ListRow>(find.byType(ListRow))
                .map((r) => r.title)
                .toList(),
            hubBefore,
          );
          expect(find.byIcon(Icons.timer_outlined), findsNothing);
          await unmount(tester);
        });
      });

      group('Progress → Goals', () {
        testWidgets('empty state before any schedule opens setup', (
          tester,
        ) async {
          await pump(tester, const PersonalRecordsScreen(), theme: theme);

          expect(find.text('FASTING'), findsOneWidget);
          expect(find.text('Track your fasts'), findsOneWidget);
          expect(
            find.text(
              'Timed fasts and fast days feed your calorie targets and '
              'weigh-in trend.',
            ),
            findsOneWidget,
          );
          // After the goal content.
          expect(
            top(tester, 'FASTING'),
            greaterThan(top(tester, 'LIFT GOALS')),
          );

          await tester.tap(
            find.widgetWithText(SecondaryButton, 'Set up fasting'),
          );
          await tester.pumpAndSettle();
          expect(find.text('Fasting schedule'), findsOneWidget);
          await unmount(tester);
        });

        testWidgets('streak and the week, opening the Fasting screen', (
          tester,
        ) async {
          await seedSchedule();
          await seedFinished(1);
          await pump(tester, const PersonalRecordsScreen(), theme: theme);

          expect(find.text('FASTING'), findsOneWidget);
          expect(find.text('Streak 1'), findsOneWidget);
          expect(find.text('1 of the last 7 days'), findsOneWidget);
          final dots = find.descendant(
            of: find.byType(GoalsFastingSection),
            matching: find.byType(DayDots),
          );
          expect(dots, findsOneWidget);
          expect(tester.widget<DayDots>(dots).days, [
            false, false, false, false, false, true, false, //
          ]);

          await tester.tap(find.text('Streak 1'));
          await tester.pumpAndSettle();
          expect(find.byType(FastingScreen), findsOneWidget);
          await unmount(tester);
        });
      });

      group('Hub', () {
        testWidgets('a Fasting row in Tracking opens the Fasting screen', (
          tester,
        ) async {
          await seedSchedule();
          await pump(tester, const SettingsScreen(), theme: theme);

          final row = find.widgetWithText(ListRow, '16:8');
          expect(row, findsOneWidget);
          expect(tester.widget<ListRow>(row).title, 'Fasting');
          // In the Tracking group, after Supplements.
          expect(
            tester.getTopLeft(row).dy,
            greaterThan(
              tester.getTopLeft(find.widgetWithText(ListRow, 'Supplements')).dy,
            ),
          );
          expect(
            tester.getTopLeft(row).dy,
            lessThan(top(tester, 'APPEARANCE')),
          );

          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(find.byType(FastingScreen), findsOneWidget);
          await unmount(tester);
        });
      });
    });
  }
}
