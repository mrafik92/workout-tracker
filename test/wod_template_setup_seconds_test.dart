import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/flash/flash_workouts_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// #57: a workout's set-up time survives duplication and is edited next to
/// its default rest, with 0 shown as "Off".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    FlutterLocalNotificationsPlatform.instance =
        _FakeFlutterLocalNotificationsPlatform();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('duplicating a program keeps each workout\'s set-up time', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dao = db.programsDao;

    final programId = await dao.insertProgram(
      ProgramsCompanion.insert(name: 'Strength'),
    );
    final phaseId = await dao.insertPhase(
      ProgramPhasesCompanion.insert(
        programId: programId,
        phaseNumber: 1,
        name: 'Base',
        durationWeeks: 4,
      ),
    );
    await dao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(phaseId),
        wodNumber: const Value(1),
        name: const Value('Push'),
        setupSeconds: const Value(0),
      ),
    );
    await dao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(phaseId),
        wodNumber: const Value(2),
        name: const Value('Pull'),
        setupSeconds: const Value(45),
      ),
    );

    final copyId = await dao.duplicateProgram(programId, 'Strength 2');
    final copyPhase = (await dao.getPhasesForProgram(copyId)).single;
    final copies = await dao.getWodTemplatesForPhase(copyPhase.id);
    expect(
      {for (final w in copies) w.name: w.setupSeconds},
      {'Push': 0, 'Pull': 45},
    );
  });

  Future<AppDatabase> pumpEditor(
    WidgetTester tester,
    WodTemplate? existing, {
    required AppDatabase db,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => showFlashWorkoutDialog(
                  context,
                  ref,
                  existing,
                  openExercisesOnCreate: false,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return db;
  }

  Finder setupField() => find.bySemanticsLabel('Set-up time');
  // The sheet's second stepper (after Default rest) is Set-up time.
  Finder setupStep(String tooltip) => find
      .byIcon(tooltip == 'Decrease' ? Icons.remove_rounded : Icons.add_rounded)
      .at(1);

  testWidgets('a new flash workout saves its set-up time, 0 as "Off"', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await pumpEditor(tester, null, db: db);

    expect(setupField(), findsOneWidget);
    expect(find.text('60 s'), findsWidgets);

    for (var i = 0; i < 4; i++) {
      await tester.tap(setupStep('Decrease'));
      await tester.pump();
    }
    expect(find.text('Off'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Abs');
    await tester.pump();
    await tester.ensureVisible(find.text('Create and add exercises'));
    await tester.tap(find.text('Create and add exercises'));
    await tester.pumpAndSettle();

    final wod = (await db.select(db.wodTemplates).get()).single;
    expect(wod.name, 'Abs');
    expect(wod.setupSeconds, 0);
  });

  testWidgets('editing a flash workout saves a changed set-up time', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final id = await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion.insert(
        phaseId: const Value(null),
        wodNumber: 0,
        name: 'Mobility',
        setupSeconds: const Value(30),
      ),
    );
    final existing = await (db.select(
      db.wodTemplates,
    )..where((w) => w.id.equals(id))).getSingle();
    await pumpEditor(tester, existing, db: db);

    expect(find.text('30 s'), findsOneWidget);
    await tester.tap(setupStep('Increase'));
    await tester.pump();
    expect(find.text('45 s'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = await (db.select(
      db.wodTemplates,
    )..where((w) => w.id.equals(id))).getSingle();
    expect(saved.setupSeconds, 45);
    expect(saved.name, 'Mobility');
  });
}

class _FakeFlutterLocalNotificationsPlatform
    extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> cancel(int id) async {}
}
