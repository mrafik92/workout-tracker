import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/exercise_muscle_seed.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/exercise_media_provider.dart';
import 'package:workout_tracker/screens/settings/exercise_library_screen.dart';
import 'package:workout_tracker/screens/settings/widgets/exercise_figure_field.dart';
import 'package:workout_tracker/services/exercise_media_store.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/exercise_media.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Where exercise figures show and what they resolve to (spec
/// docs/specs/2026-12-04-exercise-motion.md): attached picture, then the
/// drawn figure (own key or "moves like"), then a placeholder.
void main() {
  late AppDatabase db;
  late Directory media;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    media = Directory.systemTemp.createTempSync('exercise_media_test');
  });
  tearDown(() async {
    await db.close();
    if (media.existsSync()) media.deleteSync(recursive: true);
  });

  Exercise exercise({
    String name = 'Bench Press',
    String? canonicalKey = 'bench_press',
    String? motionKey,
    String? mediaFile,
  }) => Exercise(
    id: 1,
    name: name,
    category: 'Chest',
    isTimed: false,
    trackingMode: 'weighted_reps',
    archived: false,
    deprecated: false,
    muscleNeedsReview: false,
    canonicalKey: canonicalKey,
    motionKey: motionKey,
    mediaFile: mediaFile,
    syncId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    updatedAt: DateTime.utc(2026),
  );

  /// The figures loop forever; with animations disabled they hold still so
  /// pumpAndSettle can finish.
  Widget app(Widget home) => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      exerciseMediaStoreProvider.overrideWith(
        (ref) async => ExerciseMediaStore(media),
      ),
    ],
    child: MaterialApp(
      theme: AppThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: home,
    ),
  );

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  /// A 1x1 PNG.
  final png = [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
    0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
    0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ];

  group('ExerciseMedia resolves', () {
    testWidgets('a catalog exercise to its figure', (tester) async {
      await tester.pumpWidget(
        app(Center(child: ExerciseMedia(exercise: exercise()))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MotionFigure), findsOneWidget);
    });

    testWidgets('a custom exercise to a placeholder', (tester) async {
      await tester.pumpWidget(
        app(
          Center(
            child: ExerciseMedia(
              exercise: exercise(name: 'Mine', canonicalKey: null),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MotionFigure), findsNothing);
      expect(find.byIcon(Icons.fitness_center_rounded), findsOneWidget);
    });

    testWidgets('"moves like" to the borrowed figure', (tester) async {
      final e = exercise(
        name: 'Mine',
        canonicalKey: null,
        motionKey: 'cable_curls',
      );
      expect(exerciseHasMedia(e), isTrue);
      await tester.pumpWidget(app(Center(child: ExerciseMedia(exercise: e))));
      await tester.pumpAndSettle();
      expect(find.byType(MotionFigure), findsOneWidget);
    });

    testWidgets('an attached picture over the figure', (tester) async {
      File('${media.path}/pic.png').writeAsBytesSync(png);
      await tester.pumpWidget(
        app(
          Center(
            child: ExerciseMedia(exercise: exercise(mediaFile: 'pic.png')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(MotionFigure), findsNothing);
    });

    testWidgets('a missing picture falls back to the figure', (tester) async {
      await tester.pumpWidget(
        app(
          Center(
            child: ExerciseMedia(exercise: exercise(mediaFile: 'gone.png')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MotionFigure), findsOneWidget);
    });
  });

  testWidgets('the big sheet shows the figure full width', (tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showExerciseMediaSheet(context, exercise()),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Bench Press'), findsOneWidget);
    final figure = tester.getSize(find.byType(MotionFigure));
    expect(figure.width, greaterThan(300));
  });

  group('exercise library', () {
    Future<int> seedCustom() async {
      await db.exercisesDao.syncGlobalCatalogV1();
      final id = await db.exercisesDao.insertExercise(
        const ExercisesCompanion(
          name: Value('Zed Press'),
          category: Value('Chest'),
        ),
      );
      await db.exercisesDao.setMusclesForExercise(id, const [
        ExerciseMuscleSeed.primary('Chest'),
      ]);
      return id;
    }

    Future<void> pumpLibrary(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const ExerciseLibraryScreen()));
      await tester.pumpAndSettle();
    }

    Future<void> openEditor(WidgetTester tester, String name) async {
      await tester.enterText(find.byType(TextField).first, name);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      expect(find.text('Edit exercise'), findsOneWidget);
    }

    testWidgets('rows lead with a still thumbnail', (tester) async {
      await seedCustom();
      await pumpLibrary(tester);
      await tester.enterText(find.byType(TextField).first, 'bench press');
      await tester.pumpAndSettle();
      final thumbs = tester.widgetList<MotionFigure>(find.byType(MotionFigure));
      expect(thumbs, isNotEmpty);
      expect(
        thumbs.every((f) => !f.animate && f.size == ExerciseMedia.thumbSize),
        isTrue,
      );
      await unmount(tester);
    });

    testWidgets('a catalog exercise shows its figure without controls', (
      tester,
    ) async {
      await seedCustom();
      await pumpLibrary(tester);
      await openEditor(tester, 'Bench Press');
      expect(find.byType(ExerciseFigureField), findsOneWidget);
      expect(find.text('Moves like'), findsNothing);
      expect(find.text('Attach picture or GIF'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a custom exercise borrows a figure with "Moves like"', (
      tester,
    ) async {
      final id = await seedCustom();
      await pumpLibrary(tester);
      await openEditor(tester, 'Zed Press');
      expect(find.text('Attach picture or GIF'), findsOneWidget);

      await tester.tap(find.text('Moves like'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'cable curls');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cable Curls').last);
      await tester.pumpAndSettle();

      expect(find.text('Cable Curls'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ExerciseFigureField),
          matching: find.byType(MotionFigure),
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
      await tester.pumpAndSettle();
      final saved = await db.exercisesDao.getExercise(id);
      expect(saved!.motionKey, 'cable_curls');
      expect(saved.mediaFile, isNull);
      await unmount(tester);
    });

    testWidgets('removing a picture asks first, then deletes the file', (
      tester,
    ) async {
      final id = await seedCustom();
      File('${media.path}/old.png').writeAsBytesSync(png);
      await db.exercisesDao.setExerciseMedia(
        id,
        mediaFile: const Value('old.png'),
      );
      await pumpLibrary(tester);
      await openEditor(tester, 'Zed Press');
      expect(find.text('Replace picture'), findsOneWidget);

      await tester.tap(find.text('Remove picture'));
      await tester.pumpAndSettle();
      expect(find.text('Remove picture?'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Attach picture or GIF'), findsOneWidget);

      // Saving deletes the old file with real I/O: let it run.
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final saved = await db.exercisesDao.getExercise(id);
      expect(saved!.mediaFile, isNull);
      expect(File('${media.path}/old.png').existsSync(), isFalse);
      await unmount(tester);
    });
  });
}
