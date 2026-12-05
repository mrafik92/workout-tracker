import 'package:drift/drift.dart' show OrderingTerm, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:workout_tracker/database/app_database.dart';

/// Schema v31 -> v32 migration test: fasting (spec §3).
///
/// Adds the `fasts` and `fasting_days` tables (with the live-`day` unique
/// index), the fasting schedule columns on `user_profiles`,
/// `bodyweight_entries.fasted_override` and `workout_sessions.fasted_minutes`.
/// Additive only. Seeds the v31 shape of the three touched tables with raw
/// SQL, opens it through [AppDatabase] so `onUpgrade` and `beforeOpen` run,
/// and checks:
///   - the new tables, index and columns exist, with their defaults
///   - nothing is lost (every row and value from before is still there)
///   - the sync unique indexes and triggers exist on the new tables and fire
///   - reopening is a no-op, and a v31 database built from the full schema
///     upgrades too
const _createUserProfilesV31 = '''
  CREATE TABLE user_profiles (
    sync_id TEXT NOT NULL, user_id TEXT NULL, updated_at INTEGER NOT NULL,
    deleted_at INTEGER NULL,
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL DEFAULT '',
    gender TEXT NOT NULL DEFAULT 'male',
    age INTEGER NULL, height_cm REAL NULL, weight_kg REAL NULL,
    target_weight_kg REAL NULL,
    fitness_goal TEXT NOT NULL DEFAULT 'maintain',
    activity_level TEXT NOT NULL DEFAULT 'moderate',
    weekly_rate_kg REAL NULL, plan_start_date INTEGER NULL,
    plan_start_weight_kg REAL NULL, plan_target_date INTEGER NULL,
    weigh_in_interval_days INTEGER NULL,
    weigh_in_reminders_enabled INTEGER NULL DEFAULT 1
      CHECK (weigh_in_reminders_enabled IN (0, 1)),
    weigh_in_last_reminder_at INTEGER NULL
  );
''';

const _createBodyweightEntriesV31 = '''
  CREATE TABLE bodyweight_entries (
    sync_id TEXT NOT NULL, user_id TEXT NULL, updated_at INTEGER NOT NULL,
    deleted_at INTEGER NULL,
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    date INTEGER NOT NULL,
    weight_kg REAL NOT NULL,
    notes TEXT NULL
  );
''';

const _createWorkoutSessionsV31 = '''
  CREATE TABLE workout_sessions (
    sync_id TEXT NOT NULL, user_id TEXT NULL, updated_at INTEGER NOT NULL,
    deleted_at INTEGER NULL,
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    date INTEGER NOT NULL,
    workout_name TEXT NOT NULL,
    wod_template_id INTEGER NULL,
    week_number INTEGER NULL,
    notes TEXT NULL
  );
''';

const _profileColumns = [
  'fasting_protocol',
  'fasting_target_minutes',
  'fasting_start_minute_of_day',
  'fast_days_mask',
  'fast_day_type',
  'fast_day_kcal',
  'fasting_calorie_mode',
  'fasting_schedule_since',
  'fasting_reminders_enabled',
];

void main() {
  late Database raw;

  Future<Set<String>> columnsOf(AppDatabase db, String table) async =>
      (await db.customSelect('PRAGMA table_info($table)').get())
          .map((r) => r.read<String>('name'))
          .toSet();

  Future<Set<String>> namesOf(AppDatabase db, String type) async =>
      (await db
              .customSelect(
                'SELECT name FROM sqlite_master WHERE type = ?',
                variables: [Variable.withString(type)],
              )
              .get())
          .map((r) => r.read<String>('name'))
          .toSet();

  setUp(() {
    raw = sqlite3.openInMemory();
    raw.execute(_createUserProfilesV31);
    raw.execute(_createBodyweightEntriesV31);
    raw.execute(_createWorkoutSessionsV31);
    raw.execute('''
      INSERT INTO user_profiles
        (id, name, gender, age, weight_kg, target_weight_kg, fitness_goal,
         weekly_rate_kg, weigh_in_interval_days, weigh_in_reminders_enabled,
         sync_id, updated_at)
      VALUES (1, 'Sam', 'female', 34, 82.5, 75.0, 'lose', 0.5, 7, 0,
              'up-1', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO bodyweight_entries (id, date, weight_kg, notes, sync_id, updated_at)
      VALUES
        (1, 1700000000, 82.5, 'morning', 'bw-1', 1700000000),
        (2, 1700600000, 82.1, NULL, 'bw-2', 1700000000);
    ''');
    raw.execute('''
      INSERT INTO workout_sessions
        (id, date, workout_name, wod_template_id, week_number, notes,
         sync_id, updated_at)
      VALUES
        (1, 1700000000, 'Push', NULL, 2, 'felt strong', 'ws-1', 1700000000),
        (2, 1700300000, 'Pull', NULL, NULL, NULL, 'ws-2', 1700000000);
    ''');
    raw.execute('PRAGMA user_version = 31');
  });

  tearDown(() => raw.dispose());

  AppDatabase open() => AppDatabase.forTesting(
    NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
  );

  test('v31 -> v32 creates the fasting tables, index and columns', () async {
    final db = open();
    addTearDown(db.close);

    await db.customSelect('SELECT 1').get(); // opens and migrates
    expect(db.schemaVersion, 32);
    expect(
      raw.select('PRAGMA user_version').single.values.single,
      db.schemaVersion,
    );
    expect(await namesOf(db, 'table'), containsAll(['fasts', 'fasting_days']));
    expect(
      await columnsOf(db, 'fasts'),
      containsAll([
        'id',
        'started_at',
        'ended_at',
        'target_minutes',
        'protocol',
        'notes',
        'sync_id',
        'user_id',
        'updated_at',
        'deleted_at',
      ]),
    );
    expect(
      await columnsOf(db, 'fasting_days'),
      containsAll([
        'id',
        'day',
        'type',
        'kcal_target',
        'status',
        'notes',
        'sync_id',
        'updated_at',
        'deleted_at',
      ]),
    );
    expect(
      await namesOf(db, 'index'),
      containsAll([
        'idx_fasting_days_live_day',
        'idx_fasts_sync_id',
        'idx_fasting_days_sync_id',
      ]),
    );
    expect(await columnsOf(db, 'user_profiles'), containsAll(_profileColumns));
    expect(
      await columnsOf(db, 'bodyweight_entries'),
      contains('fasted_override'),
    );
    expect(await columnsOf(db, 'workout_sessions'), contains('fasted_minutes'));
  });

  test('new columns default to "no fasting" on existing rows', () async {
    final db = open();
    addTearDown(db.close);

    final profile = (await db.userProfileDao.getProfile())!;
    expect(profile.fastingProtocol, isNull);
    expect(profile.fastingTargetMinutes, isNull);
    expect(profile.fastingStartMinuteOfDay, isNull);
    expect(profile.fastDaysMask, isNull);
    expect(profile.fastDayType, isNull);
    expect(profile.fastDayKcal, isNull);
    expect(profile.fastingCalorieMode, isNull);
    expect(profile.fastingScheduleSince, isNull);
    expect(profile.fastingRemindersEnabled, isTrue);
    expect(await db.userProfileDao.getFastingSchedule(), isNull);

    final bw = await db.select(db.bodyweightEntries).get();
    expect(bw.map((b) => b.fastedOverride), [null, null]);
    final sessions = await db.select(db.workoutSessions).get();
    expect(sessions.map((s) => s.fastedMinutes), [null, null]);
  });

  test('v31 -> v32 keeps every row and value', () async {
    final db = open();
    addTearDown(db.close);

    final profile = (await db.userProfileDao.getProfile())!;
    expect(profile.name, 'Sam');
    expect(profile.gender, 'female');
    expect(profile.age, 34);
    expect(profile.weightKg, 82.5);
    expect(profile.targetWeightKg, 75.0);
    expect(profile.fitnessGoal, 'lose');
    expect(profile.weeklyRateKg, 0.5);
    expect(profile.weighInIntervalDays, 7);
    expect(profile.weighInRemindersEnabled, isFalse);
    expect(profile.syncId, 'up-1');

    final bw = await (db.select(
      db.bodyweightEntries,
    )..orderBy([(b) => OrderingTerm(expression: b.id)])).get();
    expect(bw.map((b) => b.weightKg), [82.5, 82.1]);
    expect(bw.map((b) => b.notes), ['morning', null]);
    expect(bw.map((b) => b.syncId), ['bw-1', 'bw-2']);

    final sessions = await (db.select(
      db.workoutSessions,
    )..orderBy([(s) => OrderingTerm(expression: s.id)])).get();
    expect(sessions.map((s) => s.workoutName), ['Push', 'Pull']);
    expect(sessions.map((s) => s.weekNumber), [2, null]);
    expect(sessions.map((s) => s.notes), ['felt strong', null]);
    expect(sessions.map((s) => s.syncId), ['ws-1', 'ws-2']);
  });

  test('the sync triggers exist on the new tables and fire', () async {
    final db = open();
    addTearDown(db.close);

    final triggers = await namesOf(db, 'trigger');
    expect(
      triggers,
      containsAll([
        'trg_sync_touch_fasts',
        'trg_sync_del_fasts',
        'trg_sync_touch_fasting_days',
        'trg_sync_del_fasting_days',
      ]),
    );

    await db.customStatement('''
      INSERT INTO fasts
        (id, started_at, target_minutes, protocol, sync_id, updated_at)
      VALUES (1, 1700000000, 960, '16_8', 'f-1', 1700000000);
    ''');
    await db.customStatement('''
      INSERT INTO fasting_days
        (id, day, type, kcal_target, status, sync_id, updated_at)
      VALUES (1, 1700000000, 'modified', 500, 'done', 'fd-1', 1700000000);
    ''');

    await db.customStatement('UPDATE fasts SET ended_at = 1700057600');
    final touched = await db
        .customSelect('SELECT updated_at FROM fasts WHERE id = 1')
        .getSingle();
    expect(touched.read<int>('updated_at'), greaterThan(1700000000));

    await db.customStatement('DELETE FROM fasts WHERE id = 1');
    await db.customStatement('DELETE FROM fasting_days WHERE id = 1');
    final tombstones = await db
        .customSelect(
          'SELECT table_name, sync_id FROM ${AppDatabase.kSyncTombstonesTable} '
          'ORDER BY table_name',
        )
        .get();
    expect(
      tombstones.map(
        (r) => '${r.read<String>('table_name')}:${r.read<String>('sync_id')}',
      ),
      ['fasting_days:fd-1', 'fasts:f-1'],
    );
  });

  test('the live-day index allows one live row per day', () async {
    final db = open();
    addTearDown(db.close);

    await db.customStatement('''
      INSERT INTO fasting_days (day, type, sync_id, updated_at)
      VALUES (1700000000, 'water', 'fd-a', 1700000000);
    ''');
    await expectLater(
      db.customStatement('''
        INSERT INTO fasting_days (day, type, sync_id, updated_at)
        VALUES (1700000000, 'modified', 'fd-b', 1700000000);
      '''),
      throwsA(isA<SqliteException>()),
    );
    // A soft-deleted row does not block a live one on the same day.
    await db.customStatement(
      "UPDATE fasting_days SET deleted_at = 1700000500 WHERE sync_id = 'fd-a'",
    );
    await db.customStatement('''
      INSERT INTO fasting_days (day, type, sync_id, updated_at)
      VALUES (1700000000, 'modified', 'fd-b', 1700000000);
    ''');
    expect(await db.select(db.fastingDays).get(), hasLength(2));
  });

  test('reopening a migrated database is a no-op', () async {
    for (var i = 0; i < 2; i++) {
      final db = open();
      expect(
        await columnsOf(db, 'user_profiles'),
        containsAll(_profileColumns),
      );
      expect(await db.select(db.workoutSessions).get(), hasLength(2));
      expect(await db.select(db.bodyweightEntries).get(), hasLength(2));
      await db.close();
    }
  });

  test('re-running the v32 step on a v32 database changes nothing', () async {
    // A device whose v32 step half-ran: tables and columns already there.
    final first = open();
    await first.customSelect('SELECT 1').get();
    await first.close();
    raw.execute('PRAGMA user_version = 31');

    final db = open();
    addTearDown(db.close);
    expect(await namesOf(db, 'table'), containsAll(['fasts', 'fasting_days']));
    expect(await db.select(db.workoutSessions).get(), hasLength(2));
  });

  test('a full v31 schema upgrades too', () async {
    final full = sqlite3.openInMemory();
    addTearDown(full.dispose);
    final seed = AppDatabase.forTesting(
      NativeDatabase.opened(full, closeUnderlyingOnClose: false),
    );
    await seed.customSelect('SELECT 1').get();
    await seed.close();
    // Back to v31: drop everything v32 added.
    full.execute('DROP TABLE fasts');
    full.execute('DROP TABLE fasting_days');
    for (final c in _profileColumns) {
      full.execute('ALTER TABLE user_profiles DROP COLUMN $c');
    }
    full.execute('ALTER TABLE bodyweight_entries DROP COLUMN fasted_override');
    full.execute('ALTER TABLE workout_sessions DROP COLUMN fasted_minutes');
    full.execute('PRAGMA user_version = 31');

    final db = AppDatabase.forTesting(
      NativeDatabase.opened(full, closeUnderlyingOnClose: false),
    );
    addTearDown(db.close);
    expect(await namesOf(db, 'table'), containsAll(['fasts', 'fasting_days']));
    expect(await namesOf(db, 'index'), contains('idx_fasting_days_live_day'));
    expect(
      await namesOf(db, 'trigger'),
      containsAll(['trg_sync_del_fasts', 'trg_sync_del_fasting_days']),
    );
    expect(await columnsOf(db, 'user_profiles'), containsAll(_profileColumns));
  });
}
