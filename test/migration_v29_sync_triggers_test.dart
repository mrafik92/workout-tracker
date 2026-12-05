import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:workout_tracker/database/app_database.dart';

/// #42: schema v29 adds `_sync_tombstones` and, per synced table, triggers
/// that bump `updated_at` on every update and record a tombstone on every
/// delete — so all write paths stay sync-ready without touching the DAOs.
void main() {
  Future<Set<String>> triggerNames(AppDatabase db) async => (await db
          .customSelect("SELECT name FROM sqlite_master WHERE type='trigger'")
          .get())
      .map((r) => r.read<String>('name'))
      .toSet();

  Set<String> expectedTriggers() => {
        for (final t in AppDatabase.syncedTables) ...{
          'trg_sync_touch_$t',
          'trg_sync_del_$t',
        },
      };

  group('migration from v28', () {
    late Database raw;

    setUp(() async {
      // Build a v28 database: today's schema minus what v29 adds.
      raw = sqlite3.openInMemory();
      final seed = AppDatabase.forTesting(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      await seed.dailyTasksDao.insertTask(
        DailyTasksCompanion.insert(name: 'Creatine'),
      );
      await seed.close();
      for (final name in expectedTriggers()) {
        raw.execute('DROP TRIGGER IF EXISTS $name');
      }
      raw.execute('DROP TABLE ${AppDatabase.kSyncTombstonesTable}');
      raw.execute('PRAGMA user_version = 28');
    });

    tearDown(() => raw.dispose());

    test('adds the tombstone table and both triggers for every synced table',
        () async {
      final db = AppDatabase.forTesting(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      addTearDown(db.close);

      expect(await triggerNames(db), containsAll(expectedTriggers()));
      final tombstones = await db
          .customSelect('SELECT * FROM ${AppDatabase.kSyncTombstonesTable}')
          .get();
      expect(tombstones, isEmpty);
      // No rows lost.
      final tasks = await db.dailyTasksDao.getAllTasks();
      expect(tasks.map((t) => t.name), ['Creatine']);
      expect(
        raw.select('PRAGMA user_version').single.values.single,
        db.schemaVersion,
      );
    });

    test('is idempotent across reopen', () async {
      for (var i = 0; i < 2; i++) {
        final db = AppDatabase.forTesting(
          NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
        );
        expect(await triggerNames(db), containsAll(expectedTriggers()));
        await db.close();
      }
    });
  });

  group('triggers', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('exist on a fresh install', () async {
      expect(await triggerNames(db), containsAll(expectedTriggers()));
    });

    test('an update that leaves updatedAt alone bumps it', () async {
      final old = DateTime.utc(2020);
      final id = await db.dailyTasksDao.insertTask(
        DailyTasksCompanion.insert(name: 'Creatine', updatedAt: Value(old)),
      );
      // DailyTasksDao.updateTask doesn't stamp updatedAt itself.
      await db.dailyTasksDao.updateTask(
        DailyTasksCompanion(id: Value(id), name: const Value('Creatine 5g')),
      );

      final task = (await db.dailyTasksDao.getAllTasks()).single;
      expect(task.name, 'Creatine 5g');
      expect(
        task.updatedAt.difference(DateTime.now()).inSeconds.abs(),
        lessThan(5),
      );
    });

    test('an update that sets updatedAt keeps that value', () async {
      final id = await db.dailyTasksDao.insertTask(
        DailyTasksCompanion.insert(
          name: 'Creatine',
          updatedAt: Value(DateTime.utc(2020)),
        ),
      );
      final stamped = DateTime.utc(2024, 5, 1);
      await db.dailyTasksDao.updateTask(
        DailyTasksCompanion(id: Value(id), updatedAt: Value(stamped)),
      );
      final task = (await db.dailyTasksDao.getAllTasks()).single;
      expect(task.updatedAt.toUtc(), stamped);
    });

    test('a delete records a tombstone with the row\'s sync id', () async {
      final id = await db.dailyTasksDao.insertTask(
        DailyTasksCompanion.insert(name: 'Creatine'),
      );
      final syncId = (await db.dailyTasksDao.getAllTasks()).single.syncId;

      await db.dailyTasksDao.deleteTask(id);

      final rows = await db
          .customSelect(
            'SELECT table_name, sync_id, deleted_at '
            'FROM ${AppDatabase.kSyncTombstonesTable}',
          )
          .get();
      expect(rows, hasLength(1));
      expect(rows.single.read<String>('table_name'), 'daily_tasks');
      expect(rows.single.read<String>('sync_id'), syncId);
      final deletedAt = rows.single.read<int>('deleted_at');
      expect(
        (DateTime.now().millisecondsSinceEpoch ~/ 1000 - deletedAt).abs(),
        lessThan(5),
      );
    });
  });
}
