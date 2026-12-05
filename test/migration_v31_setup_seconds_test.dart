import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:workout_tracker/database/app_database.dart';

/// Schema v29 -> v31: `wod_templates.setup_seconds` (INTEGER, default 60),
/// the per-workout Set up stage length (#57). Additive only.
///
/// Seeds a v29 database (today's schema minus the v30 exercise media columns
/// and the new column, with a
/// program workout, a flash workout and a template exercise), opens it
/// through [AppDatabase] so `beforeOpen` runs, and checks:
///   - the column exists and defaults to 60 for every existing workout
///   - nothing is lost
///   - the v29 sync triggers on `wod_templates` still exist and still fire
///   - reopening and a fresh database are both fine
void main() {
  late Database raw;

  Future<Set<String>> columnsOf(AppDatabase db, String table) async =>
      (await db.customSelect('PRAGMA table_info($table)').get())
          .map((r) => r.read<String>('name'))
          .toSet();

  setUp(() async {
    raw = sqlite3.openInMemory();
    final seed = AppDatabase.forTesting(
      NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
    );
    await seed.customSelect('SELECT 1').get();
    await seed.close();

    raw.execute('ALTER TABLE wod_templates DROP COLUMN setup_seconds');
    raw.execute('ALTER TABLE exercises DROP COLUMN motion_key');
    raw.execute('ALTER TABLE exercises DROP COLUMN media_file');
    raw.execute('''
      INSERT INTO programs (id, name, status, sync_id, updated_at)
      VALUES (1, 'Strength', 0, 'p-1', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO program_phases
        (id, program_id, phase_number, name, duration_weeks, sync_id, updated_at)
      VALUES (1, 1, 1, 'Base', 4, 'ph-1', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO wod_templates
        (id, phase_id, wod_number, name, rest_seconds, sync_id, updated_at)
      VALUES
        (1, 1, 1, 'Push', 120, 'w-1', 1700000000),
        (2, NULL, 0, 'Abs', 45, 'w-2', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO exercises (id, name, category, sync_id, updated_at)
      VALUES (1000, 'Test press', 'Chest', 'e-1000', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO wod_template_exercises
        (id, wod_template_id, exercise_id, sort_order, sync_id, updated_at)
      VALUES (1, 1, 1000, 0, 'wte-1', 1700000000);
    ''');
    raw.execute('PRAGMA user_version = 29');
  });

  tearDown(() => raw.dispose());

  AppDatabase open() => AppDatabase.forTesting(
    NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
  );

  test('v29 -> v31 adds setup_seconds defaulting to 60', () async {
    final db = open();
    addTearDown(db.close);

    expect(await columnsOf(db, 'wod_templates'), contains('setup_seconds'));
    final rows = await db
        .customSelect('SELECT id, setup_seconds FROM wod_templates ORDER BY id')
        .get();
    expect(rows.map((r) => r.read<int>('setup_seconds')), [60, 60]);
    expect(
      raw.select('PRAGMA user_version').single.values.single,
      db.schemaVersion,
    );
    expect(db.schemaVersion, greaterThanOrEqualTo(31));
    expect(
      await columnsOf(db, 'exercises'),
      containsAll(['motion_key', 'media_file']),
    );
  });

  test('v29 -> v31 keeps every row and value', () async {
    final db = open();
    addTearDown(db.close);

    final wods = await (db.select(
      db.wodTemplates,
    )..orderBy([(w) => OrderingTerm(expression: w.id)])).get();
    expect(wods.map((w) => w.name), ['Push', 'Abs']);
    expect(wods.map((w) => w.restSeconds), [120, 45]);
    expect(wods.map((w) => w.phaseId), [1, null]);
    expect(wods.map((w) => w.syncId), ['w-1', 'w-2']);
    expect(await db.select(db.wodTemplateExercises).get(), hasLength(1));
    expect(await db.select(db.programs).get(), hasLength(1));
    expect(await db.select(db.programPhases).get(), hasLength(1));
  });

  test('the v29 sync triggers on wod_templates survive and fire', () async {
    final db = open();
    addTearDown(db.close);

    final triggers =
        (await db
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type='trigger' "
                  "AND tbl_name='wod_templates'",
                )
                .get())
            .map((r) => r.read<String>('name'))
            .toSet();
    expect(
      triggers,
      containsAll([
        'trg_sync_touch_wod_templates',
        'trg_sync_del_wod_templates',
      ]),
    );

    await db.customStatement(
      'UPDATE wod_templates SET setup_seconds = 30 WHERE id = 2',
    );
    final updatedAt = await db
        .customSelect('SELECT updated_at FROM wod_templates WHERE id = 2')
        .getSingle();
    expect(updatedAt.read<int>('updated_at'), greaterThan(1700000000));

    await db.customStatement('DELETE FROM wod_templates WHERE id = 2');
    final tombstones = await db
        .customSelect(
          'SELECT sync_id FROM ${AppDatabase.kSyncTombstonesTable} '
          "WHERE table_name = 'wod_templates'",
        )
        .get();
    expect(tombstones.map((r) => r.read<String>('sync_id')), ['w-2']);
  });

  test('reopening a migrated database is a no-op', () async {
    for (var i = 0; i < 2; i++) {
      final db = open();
      expect(await columnsOf(db, 'wod_templates'), contains('setup_seconds'));
      await db.close();
    }
  });

  test('a fresh v31 database has the column and the default', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final id = await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion.insert(
        phaseId: const Value(null),
        wodNumber: 0,
        name: 'Fresh',
      ),
    );
    final wod = await (db.select(
      db.wodTemplates,
    )..where((w) => w.id.equals(id))).getSingle();
    expect(wod.setupSeconds, 60);
  });

  // Two branches both shipped a "v30". Whichever one a device ran, v31 must
  // leave it with all three columns and keep its values.
  group('either v30 -> v31', () {
    test('session-loop v30 (setup_seconds, no media columns) gains them',
        () async {
      raw.execute(
        'ALTER TABLE wod_templates ADD COLUMN setup_seconds INTEGER '
        'NOT NULL DEFAULT 60',
      );
      raw.execute('UPDATE wod_templates SET setup_seconds = 0 WHERE id = 2');
      raw.execute('PRAGMA user_version = 30');

      final db = open();
      addTearDown(db.close);
      expect(
        await columnsOf(db, 'exercises'),
        containsAll(['motion_key', 'media_file']),
      );
      final rows = await db
          .customSelect('SELECT setup_seconds FROM wod_templates ORDER BY id')
          .get();
      expect(rows.map((r) => r.read<int>('setup_seconds')), [60, 0]);
      final ex = await (db.select(db.exercises)
            ..where((e) => e.id.equals(1000)))
          .getSingle();
      expect(ex.name, 'Test press');
      expect(ex.motionKey, isNull);
    });

    test('main v30 (media columns, no setup_seconds) gains setup_seconds',
        () async {
      raw.execute('ALTER TABLE exercises ADD COLUMN motion_key TEXT');
      raw.execute('ALTER TABLE exercises ADD COLUMN media_file TEXT');
      raw.execute(
        "UPDATE exercises SET motion_key = 'bench_press' WHERE id = 1000",
      );
      raw.execute('PRAGMA user_version = 30');

      final db = open();
      addTearDown(db.close);
      expect(await columnsOf(db, 'wod_templates'), contains('setup_seconds'));
      final rows = await db
          .customSelect('SELECT setup_seconds FROM wod_templates ORDER BY id')
          .get();
      expect(rows.map((r) => r.read<int>('setup_seconds')), [60, 60]);
      final ex = await (db.select(db.exercises)
            ..where((e) => e.id.equals(1000)))
          .getSingle();
      expect(ex.motionKey, 'bench_press');
    });
  });
}
