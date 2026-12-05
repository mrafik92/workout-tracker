import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:workout_tracker/database/app_database.dart';

/// Schema v28 -> v29 migration test: exercise figures.
///
/// Adds two nullable columns to exercises: `motion_key` (a custom exercise
/// borrows a catalog exercise's figure) and `media_file` (an attached image
/// or GIF). Builds a real v28 database by creating the current schema and
/// dropping the two columns, seeds catalog and custom exercises with
/// history, then verifies the columns appear empty, nothing is lost, the
/// new DAO setter works, and the migration is idempotent.
void main() {
  /// A v28 database: today's schema without the v29 columns.
  Future<Database> v28Database() async {
    final raw = sqlite3.openInMemory();
    final fresh = AppDatabase.forTesting(
      NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
    );
    await fresh.exercisesDao.syncGlobalCatalogV1();
    await fresh.close();
    raw.execute('ALTER TABLE exercises DROP COLUMN motion_key;');
    raw.execute('ALTER TABLE exercises DROP COLUMN media_file;');
    raw.execute('PRAGMA user_version = 28;');
    return raw;
  }

  Set<String> columns(Database raw, String table) => {
    for (final r in raw.select('PRAGMA table_info($table)'))
      r['name'] as String,
  };

  test('v28 -> v29 adds empty motion_key and media_file, keeps every row', () async {
    final raw = await v28Database();
    expect(columns(raw, 'exercises'), isNot(contains('motion_key')));

    raw.execute(
      "INSERT INTO exercises (name, category, sync_id, updated_at) "
      "VALUES ('My Cable Thing', 'Other', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 0)",
    );
    final customId = raw.lastInsertRowId;
    raw.execute(
      "INSERT INTO workout_sessions (date, workout_name, sync_id, updated_at) "
      "VALUES (0, 'Push', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 0)",
    );
    final sessionId = raw.lastInsertRowId;
    raw.execute(
      "INSERT INTO workout_sets (session_id, exercise_id, set_number, reps, "
      "weight_kg, sync_id, updated_at) VALUES ($sessionId, $customId, 1, 8, 40, "
      "'cccccccc-cccc-4ccc-8ccc-cccccccccccc', 0)",
    );
    final before = raw.select('SELECT COUNT(*) AS n FROM exercises').first['n'];

    final db = AppDatabase.forTesting(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final all = await db.exercisesDao.getAllExercisesIncludingArchived();
    expect(all.length, before);
    expect(
      all.every((e) => e.motionKey == null && e.mediaFile == null),
      isTrue,
    );
    expect(await db.select(db.workoutSets).get(), hasLength(1));
    expect(
      columns(raw, 'exercises'),
      containsAll(['motion_key', 'media_file']),
    );

    // The new setter writes, keeps the other field, and clears with null.
    await db.exercisesDao.setExerciseMedia(
      customId,
      motionKey: const Value('cable_curls'),
    );
    await db.exercisesDao.setExerciseMedia(
      customId,
      mediaFile: const Value('x.gif'),
    );
    var custom = await db.exercisesDao.getExercise(customId);
    expect(custom!.motionKey, 'cable_curls');
    expect(custom.mediaFile, 'x.gif');
    await db.exercisesDao.setExerciseMedia(
      customId,
      mediaFile: const Value(null),
    );
    custom = await db.exercisesDao.getExercise(customId);
    expect(custom!.motionKey, 'cable_curls');
    expect(custom.mediaFile, isNull);
  });

  test(
    'a fresh v29 database has the columns and opens twice cleanly',
    () async {
      final raw = sqlite3.openInMemory();
      final first = AppDatabase.forTesting(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      await first.exercisesDao.syncGlobalCatalogV1();
      await first.close();
      expect(
        columns(raw, 'exercises'),
        containsAll(['motion_key', 'media_file']),
      );

      final again = AppDatabase.forTesting(NativeDatabase.opened(raw));
      addTearDown(again.close);
      expect(await again.exercisesDao.getAllExercises(), isNotEmpty);
    },
  );
}
