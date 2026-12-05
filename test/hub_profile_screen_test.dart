import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/theme_provider.dart';
import 'package:workout_tracker/screens/settings/profile_screen.dart';
import 'package:workout_tracker/screens/settings/settings_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/utils/profile_calculations.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Hub shows its rows with live values and keeps its actions; the profile
/// form loads, edits and saves the same fields as before the UI rework.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> seedProfile() => db.userProfileDao.upsertProfile(
    const UserProfilesCompanion(
      name: Value(''),
      gender: Value('male'),
      age: Value(25),
      heightCm: Value(170),
      weightKg: Value(69),
      targetWeightKg: Value(66),
      fitnessGoal: Value('lose'),
      activityLevel: Value('moderate'),
      weeklyRateKg: Value(0.5),
    ),
  );

  Future<void> seedSession() async {
    final ex = await db
        .into(db.exercises)
        .insert(ExercisesCompanion.insert(name: 'Bench Press'));
    final sessionId = await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        date: DateTime(2026, 12, 1, 18),
        workoutName: 'Push Day',
      ),
    );
    await db.setsDao.insertSet(
      WorkoutSetsCompanion.insert(
        sessionId: sessionId,
        exerciseId: ex,
        setNumber: 1,
        weightKg: 80,
        reps: 8,
      ),
    );
  }

  Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppThemeData.dark(), home: home),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// Scrolls Hub down until [finder] is on screen: the large title pushes
  /// the lower groups below the fold.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Fully on screen, not clipped at the bottom edge, so taps land.
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  group('Hub', () {
    testWidgets('shows grouped rows with live values', (tester) async {
      await seedProfile();
      await seedSession();
      await pump(tester, const SettingsScreen());

      expect(find.text('Hub'), findsOneWidget);
      expect(find.text('Set up your profile'), findsOneWidget);
      expect(find.textContaining('BMI 23.9 · Normal weight'), findsOneWidget);
      // Every group and row, top to bottom.
      for (final text in [
        'TRAINING',
        'Programs',
        'Flash workouts',
        'Exercises',
        'History',
        '1 session',
        'TRACKING',
        'Weight',
        'Supplements',
        'APPEARANCE',
        'Dark mode',
        'Colour',
        'DATA',
        'Clear all sessions & PRs',
        // Debug builds keep the developer entry.
        'Component gallery',
      ]) {
        await reveal(tester, find.text(text));
        expect(find.text(text), findsOneWidget, reason: text);
      }

      // The destructive row's title is red; the icon stays muted.
      final c = AppThemeData.dark().extension<AppColors>()!;
      final clear = tester.widget<Text>(find.text('Clear all sessions & PRs'));
      expect(clear.style?.color, c.danger);
      await unmount(tester);
    });

    testWidgets('dark mode row toggles the theme', (tester) async {
      final container = await pump(tester, const SettingsScreen());
      expect(container.read(themeProvider).brightness, Brightness.dark);
      // Labs has switches too: tap the one on the Dark mode row.
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListRow, 'Dark mode'),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(themeProvider).brightness, Brightness.light);
      await tester.tap(find.text('Dark mode'));
      await tester.pumpAndSettle();
      expect(container.read(themeProvider).brightness, Brightness.dark);
      await unmount(tester);
    });

    testWidgets('colour row switches the scheme and remembers it', (
      tester,
    ) async {
      final container = await pump(tester, const SettingsScreen());
      expect(container.read(themeProvider).accent, AccentScheme.blue);
      expect(find.text('Blue'), findsOneWidget);

      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      for (final scheme in AccentScheme.values) {
        expect(find.text(scheme.description), findsOneWidget);
      }
      await tester.tap(find.text('Amber'));
      await tester.pumpAndSettle();

      expect(container.read(themeProvider).accent, AccentScheme.amber);
      expect(find.text('Amber'), findsOneWidget); // the row's value
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_accent'), 'amber');
      // A fresh start reads it back.
      expect(ThemeNotifier.preload(prefs).accent, AccentScheme.amber);
      await unmount(tester);
    });

    testWidgets('background row switches to black and remembers it', (
      tester,
    ) async {
      final container = await pump(tester, const SettingsScreen());
      expect(container.read(themeProvider).background, BackgroundStyle.slate);
      await reveal(tester, find.text('Slate'));
      expect(find.text('Slate'), findsOneWidget);

      await reveal(tester, find.text('Background'));
      await tester.tap(find.text('Background'));
      await tester.pumpAndSettle();
      expect(find.text('Used in dark mode'), findsOneWidget);
      await tester.tap(find.text('Black'));
      await tester.pumpAndSettle();

      expect(container.read(themeProvider).background, BackgroundStyle.black);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_background'), 'black');
      expect(ThemeNotifier.preload(prefs).background, BackgroundStyle.black);
      // The colour scheme is untouched.
      expect(container.read(themeProvider).accent, AccentScheme.blue);
      await unmount(tester);
    });

    testWidgets('background offers Iron and it survives a restart', (
      tester,
    ) async {
      final container = await pump(tester, const SettingsScreen());

      await reveal(tester, find.text('Background'));
      await tester.tap(find.text('Background'));
      await tester.pumpAndSettle();
      expect(find.text('Warm cast-iron black'), findsOneWidget);
      await tester.tap(find.text('Iron'));
      await tester.pumpAndSettle();

      expect(container.read(themeProvider).background, BackgroundStyle.iron);
      expect(find.text('Iron'), findsOneWidget); // the row's value
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_background'), 'iron');
      // A fresh start reads it back.
      expect(ThemeNotifier.preload(prefs).background, BackgroundStyle.iron);
      await unmount(tester);
    });

    test('Iron swaps the dark ground only and keeps the scheme', () {
      final iron = AppColors.of(
        Brightness.dark,
        AccentScheme.teal,
        BackgroundStyle.iron,
      );
      expect(iron.background, const Color(0xFF131210));
      expect(iron.background, AppColors.session.background);
      expect(
        iron.accent,
        AppColors.of(Brightness.dark, AccentScheme.teal).accent,
      );
      expect(
        AppColors.of(Brightness.light, AccentScheme.blue, BackgroundStyle.iron),
        AppColors.light,
      );
      // The app default does not change.
      expect(BackgroundStyle.fromName(null), BackgroundStyle.slate);
    });

    test('black swaps the dark ground only', () {
      final black = AppColors.of(
        Brightness.dark,
        AccentScheme.amber,
        BackgroundStyle.black,
      );
      expect(black.background, const Color(0xFF0C0C0D));
      expect(
        black.accent,
        AppColors.of(Brightness.dark, AccentScheme.amber).accent,
      );
      expect(
        AppColors.of(
          Brightness.light,
          AccentScheme.blue,
          BackgroundStyle.black,
        ),
        AppColors.light,
      );
    });

    test('an unknown stored scheme falls back to Blue', () async {
      SharedPreferences.setMockInitialValues({'flutter.theme_accent': 'neon'});
      final prefs = await SharedPreferences.getInstance();
      expect(ThemeNotifier.preload(prefs).accent, AccentScheme.blue);
    });

    testWidgets('clear history asks first; cancel keeps sessions', (
      tester,
    ) async {
      await seedSession();
      await pump(tester, const SettingsScreen());

      await reveal(tester, find.text('Clear all sessions & PRs'));
      await tester.tap(find.text('Clear all sessions & PRs'));
      await tester.pumpAndSettle();
      expect(find.text('Clear all sessions & PRs?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await db.sessionsDao.getAllSessions(), hasLength(1));

      await tester.tap(find.text('Clear all sessions & PRs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear all history'));
      await tester.pumpAndSettle();
      expect(await db.sessionsDao.getAllSessions(), isEmpty);
      expect(find.text('Workout history cleared.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Profile', () {
    Future<void> openProfile(WidgetTester tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('loads the profile and shows its estimates', (tester) async {
      await seedProfile();
      await openProfile(tester);

      expect(find.text('25 yrs'), findsOneWidget);
      expect(find.text('170 cm'), findsOneWidget);
      expect(find.text('69.0 kg'), findsOneWidget);
      expect(find.text('66.0 kg'), findsOneWidget);

      final calc = ProfileCalculations(
        gender: 'male',
        age: 25,
        heightCm: 170,
        weightKg: 69,
        targetWeightKg: 66,
        fitnessGoal: 'lose',
        activityLevel: 'moderate',
        weeklyRateKg: 0.5,
      );
      await tester.scrollUntilVisible(
        find.text('Your timeline'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(calc.bmi.toStringAsFixed(1)), findsOneWidget);
      expect(find.text(calc.bmiCategory), findsOneWidget);
      expect(
        find.text('${calc.dailyCalories.round()} kcal', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Recommended'), findsNothing); // shown as rich text
      expect(
        find.textContaining('Recommended', findRichText: true),
        findsOneWidget,
      );
      // Exactly one white button on the screen.
      expect(find.byType(PrimaryButton), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('edits name, gender, goal and age, then saves', (tester) async {
      await seedProfile();
      await openProfile(tester);

      await tester.enterText(find.byType(TextField), '  Sam ');
      await tester.tap(find.text('Female'));
      await tester.tap(find.text('Build muscle'));
      await tester.pumpAndSettle();
      expect(find.text('How fast to build'), findsOneWidget);

      // Age picker: move the wheel down one item, then Done.
      await tester.tap(find.text('25 yrs'));
      await tester.pumpAndSettle();
      expect(find.byType(WheelPicker), findsOneWidget);
      await tester.drag(find.byType(ListWheelScrollView), const Offset(0, -44));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('26 yrs'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsNothing);

      final saved = (await db.userProfileDao.getProfile())!;
      expect(saved.name, 'Sam');
      expect(saved.gender, 'female');
      expect(saved.fitnessGoal, 'build');
      expect(saved.age, 26);
      expect(saved.heightCm, 170);
      await unmount(tester);
    });

    testWidgets('dismissing a picker keeps the old value', (tester) async {
      await seedProfile();
      await openProfile(tester);
      await tester.tap(find.text('170 cm'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListWheelScrollView), const Offset(0, -88));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20)); // scrim
      await tester.pumpAndSettle();
      expect(find.text('170 cm'), findsOneWidget);
      await unmount(tester);
    });
  });
}
