import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasted_training_providers.dart';
import 'package:workout_tracker/screens/fasting/widgets/fasted_vs_fed_tile.dart';
import 'package:workout_tracker/screens/history/session_detail_screen.dart';
import 'package:workout_tracker/screens/history/session_history_screen.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// Fasting F7 (spec §5.4): fasted-vs-fed volume, its minimums, the tile,
/// and "Fasted 16 h" in History.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  late int nextExercise;
  setUp(() => nextExercise = 0);

  /// A workout template [id] with nothing in it.
  Future<void> template(int id) async {
    if (id == 1) {
      await db
          .into(db.programs)
          .insert(
            ProgramsCompanion.insert(
              id: const Value(1),
              name: 'P',
              status: const Value(0),
            ),
          );
      await db
          .into(db.programPhases)
          .insert(
            ProgramPhasesCompanion.insert(
              id: const Value(1),
              programId: 1,
              phaseNumber: 1,
              name: 'Base',
              durationWeeks: 4,
            ),
          );
    }
    await db
        .into(db.wodTemplates)
        .insert(
          WodTemplatesCompanion.insert(
            id: Value(id),
            phaseId: const Value(1),
            wodNumber: id,
            name: 'Workout $id',
          ),
        );
  }

  /// A session of [templateId] at [date] whose sets add up to [volume] kg
  /// (one set of volume / 10 kg × 10).
  Future<int> session({
    int? templateId,
    required DateTime date,
    required double volume,
    int? fastedMinutes,
    String name = 'Push Day',
  }) async {
    final exercise = await db
        .into(db.exercises)
        .insert(ExercisesCompanion.insert(name: 'Lift ${nextExercise++}'));
    return db.sessionsDao.saveCompletedSession(
      WorkoutSessionsCompanion.insert(
        date: date,
        workoutName: name,
        wodTemplateId: Value(templateId),
        fastedMinutes: Value(fastedMinutes),
      ),
      (id) => [
        if (volume > 0)
          WorkoutSetsCompanion.insert(
            sessionId: id,
            exerciseId: exercise,
            setNumber: 1,
            weightKg: volume / 10,
            reps: 10,
          ),
      ],
    );
  }

  final now = DateTime(2026, 12, 5, 12);
  DateTime daysAgo(int d) => DateTime(2026, 12, 5 - d, 12);

  group('SessionsDao.fastedVsFedVolume', () {
    test('returns template sessions in the window with their volume', () async {
      await template(1);
      await session(templateId: 1, date: daysAgo(3), volume: 4000);
      await session(
        templateId: 1,
        date: daysAgo(10),
        volume: 3600,
        fastedMinutes: 960,
      );
      // Two sets: volume is SUM(weight × reps), as History counts it.
      final twoSets = await session(templateId: 1, date: daysAgo(1), volume: 0);
      final ex = await db
          .into(db.exercises)
          .insert(ExercisesCompanion.insert(name: 'Row'));
      for (var i = 0; i < 2; i++) {
        await db.setsDao.insertSet(
          WorkoutSetsCompanion.insert(
            sessionId: twoSets,
            exerciseId: ex,
            setNumber: i + 1,
            weightKg: 50,
            reps: 10,
          ),
        );
      }
      // Left out: older than 90 days, and a session with no template.
      await session(templateId: 1, date: daysAgo(91), volume: 9999);
      await session(date: daysAgo(2), volume: 9999);

      final samples = await db.sessionsDao.fastedVsFedVolume(now: now);
      expect(samples.map((s) => (s.templateId, s.volume, s.fastedMinutes)), [
        (1, 3600.0, 960),
        (1, 4000.0, null),
        (1, 1000.0, null),
      ]);
      expect(samples.first.date, daysAgo(10));
    });
  });

  group('fastedVsFedProvider', () {
    ProviderContainer container({bool flagOn = true}) {
      SharedPreferences.setMockInitialValues({
        if (flagOn) 'feature_flag_fasting': true,
      });
      final c = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<FastedVsFed?> read(ProviderContainer c) async {
      await c.read(featureFlagsProvider.notifier).ready;
      return c.read(fastedVsFedProvider.future);
    }

    final today = DateTime.now();
    DateTime ago(int d) => today.subtract(Duration(days: d));

    test('needs two fasted and two fed sessions of a template', () async {
      await template(1);
      await session(templateId: 1, date: ago(1), volume: 4000);
      await session(templateId: 1, date: ago(2), volume: 4000);
      await session(
        templateId: 1,
        date: ago(3),
        volume: 3800,
        fastedMinutes: 960,
      );
      final one = await read(container());
      expect(one!.hasComparison, isFalse);
      expect(one.fastedSessions, 1);
    });

    test('one fed session is not enough either', () async {
      await template(1);
      await session(templateId: 1, date: ago(1), volume: 4000);
      for (var i = 2; i < 5; i++) {
        await session(
          templateId: 1,
          date: ago(i),
          volume: 3800,
          fastedMinutes: 960,
        );
      }
      expect((await read(container()))!.hasComparison, isFalse);
    });

    test('compares a template that meets the minimums', () async {
      await template(1);
      await template(2);
      await session(templateId: 1, date: ago(1), volume: 4000);
      await session(templateId: 1, date: ago(2), volume: 4000);
      await session(
        templateId: 1,
        date: ago(3),
        volume: 3800,
        fastedMinutes: 960,
      );
      await session(
        templateId: 1,
        date: ago(4),
        volume: 3880,
        fastedMinutes: 1000,
      );
      // Template 2 has one fasted session: counted, not compared.
      await session(templateId: 2, date: ago(1), volume: 2000);
      await session(templateId: 2, date: ago(2), volume: 2000);
      await session(
        templateId: 2,
        date: ago(3),
        volume: 1000,
        fastedMinutes: 900,
      );

      final r = (await read(container()))!;
      expect(r.comparedTemplates, 1);
      expect(r.fastedSessions, 3);
      expect(r.volumeChange, closeTo(-0.04, 1e-9));
      expect(fastedVolumeChangeText(r.volumeChange!), '−4 %');
    });

    test('is null with the flag off', () async {
      await template(1);
      expect(await read(container(flagOn: false)), isNull);
    });
  });

  group('formatting', () {
    test('fasted label', () {
      expect(fastedLabel(16 * 60 + 40), 'Fasted 16 h');
      expect(fastedLabel(45), 'Fasted 45 min');
      expect(fastedLabel(60), 'Fasted 1 h');
    });

    test('volume change', () {
      expect(fastedVolumeChangeText(-0.041), '−4 %');
      expect(fastedVolumeChangeText(0.03), '+3 %');
      expect(fastedVolumeChangeText(0.001), '0 %');
    });
  });

  group('FastedVsFedTile', () {
    Future<void> pumpTile(WidgetTester tester, FastedVsFed? r, ThemeData t) =>
        tester.pumpWidget(
          MaterialApp(
            theme: t,
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 170, child: FastedVsFedTile(result: r)),
              ),
            ),
          ),
        );

    for (final (name, theme) in [
      ('dark', AppThemeData.dark()),
      ('light', AppThemeData.light()),
    ]) {
      testWidgets('shows the change over "Fasted vol." ($name)', (
        tester,
      ) async {
        await pumpTile(
          tester,
          const FastedVsFed(
            fastedSessions: 6,
            comparedTemplates: 2,
            volumeChange: -0.04,
          ),
          theme,
        );
        expect(find.text('Fasted vs fed'), findsOneWidget);
        expect(find.text('−4 %', findRichText: true), findsOneWidget);
        expect(find.text('Fasted vol.'), findsOneWidget);
        expect(find.text('6 fasted sessions'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('below the minimums says so ($name)', (tester) async {
        await pumpTile(
          tester,
          const FastedVsFed(fastedSessions: 1, comparedTemplates: 0),
          theme,
        );
        expect(find.text(FastedVsFedTile.notEnoughText), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('while loading reads as not enough', (tester) async {
      await pumpTile(tester, null, AppThemeData.dark());
      expect(find.text(FastedVsFedTile.notEnoughText), findsOneWidget);
    });
  });

  group('History', () {
    Future<void> pump(WidgetTester tester, Widget home, bool flagOn) async {
      SharedPreferences.setMockInitialValues({
        if (flagOn) 'feature_flag_fasting': true,
      });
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

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    }

    Finder metaContaining(String s) =>
        find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(s));

    testWidgets('a fasted session row shows "Fasted 16 h"', (tester) async {
      await session(date: daysAgo(1), volume: 4000, fastedMinutes: 16 * 60 + 5);
      await session(date: daysAgo(2), volume: 4000, name: 'Pull Day');
      await pump(tester, const SessionHistoryScreen(), true);
      expect(metaContaining('Fasted 16 h'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('with the flag off no row shows it', (tester) async {
      await session(date: daysAgo(1), volume: 4000, fastedMinutes: 16 * 60);
      await pump(tester, const SessionHistoryScreen(), false);
      expect(find.text('Push Day'), findsOneWidget);
      expect(metaContaining('Fasted'), findsNothing);
      await unmount(tester);
    });

    for (final flagOn in [true, false]) {
      testWidgets('the session detail ${flagOn ? 'shows' : 'hides'} it', (
        tester,
      ) async {
        final id = await session(
          date: DateTime(2026, 12, 3, 18),
          volume: 4000,
          fastedMinutes: 16 * 60,
        );
        final s = (await db.sessionsDao.getAllSessions()).firstWhere(
          (s) => s.id == id,
        );
        await pump(tester, SessionDetailScreen(session: s), flagOn);
        expect(
          metaContaining('Fasted 16 h'),
          flagOn ? findsOneWidget : findsNothing,
        );
        expect(metaContaining('Thu, '), findsOneWidget);
        await unmount(tester);
      });
    }
  });
}
