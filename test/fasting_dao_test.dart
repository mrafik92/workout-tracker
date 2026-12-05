import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/fasting_dao.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/providers/data_changes_provider.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_providers.dart';

/// FastingDao and the fasting schedule on UserProfileDao (schema v32,
/// fasting spec §3).
void main() {
  late AppDatabase db;
  late FastingDao dao;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dao = db.fastingDao;
  });
  tearDown(() => db.close());

  Future<List<String>> tombstones(String table) async =>
      (await db
              .customSelect(
                'SELECT sync_id FROM ${AppDatabase.kSyncTombstonesTable} '
                'WHERE table_name = ?',
                variables: [Variable.withString(table)],
              )
              .get())
          .map((r) => r.read<String>('sync_id'))
          .toList();

  final t0 = DateTime(2026, 12, 1, 20);

  group('timed fasts', () {
    test('startFast inserts an open fast', () async {
      final id = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      final open = await dao.getOpenFast();
      expect(open?.id, id);
      expect(open?.startedAt, t0);
      expect(open?.endedAt, isNull);
      expect(open?.targetMinutes, 960);
      expect(open?.protocol, '16_8');
      expect(open?.syncId, isNotEmpty);
    });

    test('startFast refuses while a fast is open', () async {
      final first = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      await expectLater(
        dao.startFast(
          startedAt: t0.add(const Duration(hours: 1)),
          targetMinutes: 1440,
          protocol: '24h',
        ),
        throwsA(
          isA<FastAlreadyRunningException>().having(
            (e) => e.openFastId,
            'openFastId',
            first,
          ),
        ),
      );
      expect(await dao.getFasts(), hasLength(1));

      // Once it ends, a new one can start.
      await dao.endFast(first, t0.add(const Duration(hours: 16)));
      final second = await dao.startFast(
        startedAt: t0.add(const Duration(days: 1)),
        targetMinutes: 960,
        protocol: '16_8',
      );
      expect((await dao.getOpenFast())?.id, second);
    });

    test('startFast rejects a target outside 1 h to 72 h', () async {
      for (final minutes in [59, 4321]) {
        await expectLater(
          () => dao.startFast(
            startedAt: t0,
            targetMinutes: minutes,
            protocol: 'custom',
          ),
          throwsRangeError,
        );
      }
      await dao.startFast(
        startedAt: t0,
        targetMinutes: 4320,
        protocol: 'custom',
      );
      expect(await dao.getFasts(), hasLength(1));
    });

    test('endFast closes the fast', () async {
      final id = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      final end = t0.add(const Duration(hours: 16, minutes: 5));
      expect(await dao.endFast(id, end), isTrue);
      expect(await dao.getOpenFast(), isNull);
      expect((await dao.getFast(id))?.endedAt, end);
      expect(await dao.endFast(id + 99, end), isFalse);
    });

    test('updateFast edits times, target and notes', () async {
      final id = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      final start = t0.subtract(const Duration(minutes: 30));
      await dao.updateFast(
        id,
        FastsCompanion(
          startedAt: Value(start),
          targetMinutes: const Value(1080),
          protocol: const Value('18_6'),
          notes: const Value('forgot to press start'),
        ),
      );
      final f = (await dao.getFast(id))!;
      expect(f.startedAt, start);
      expect(f.targetMinutes, 1080);
      expect(f.protocol, '18_6');
      expect(f.notes, 'forgot to press start');
      expect(
        () =>
            dao.updateFast(id, const FastsCompanion(targetMinutes: Value(10))),
        throwsRangeError,
      );
    });

    test('updateFast refuses to reopen a fast while another is open', () async {
      final done = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      await dao.endFast(done, t0.add(const Duration(hours: 16)));
      await dao.startFast(
        startedAt: t0.add(const Duration(days: 1)),
        targetMinutes: 960,
        protocol: '16_8',
      );
      await expectLater(
        dao.updateFast(done, const FastsCompanion(endedAt: Value(null))),
        throwsA(isA<FastAlreadyRunningException>()),
      );
      expect((await dao.getFast(done))?.endedAt, isNotNull);
    });

    test(
      'watchFasts lists live fasts newest first, optionally since a time',
      () async {
        for (var d = 0; d < 3; d++) {
          final id = await dao.startFast(
            startedAt: t0.add(Duration(days: d)),
            targetMinutes: 960,
            protocol: '16_8',
          );
          await dao.endFast(id, t0.add(Duration(days: d, hours: 16)));
        }
        final all = await dao.watchFasts().first;
        expect(all.map((f) => f.startedAt.day), [3, 2, 1]);
        final recent = await dao
            .watchFasts(since: t0.add(const Duration(days: 1)))
            .first;
        expect(recent.map((f) => f.startedAt.day), [3, 2]);

        // A soft-deleted row (from a future sync) is not live.
        await db.customStatement(
          'UPDATE fasts SET deleted_at = 1 WHERE id = ?',
          [all.first.id],
        );
        expect(await dao.getFasts(), hasLength(2));
      },
    );

    test('deleteFast removes the row and leaves a tombstone', () async {
      final id = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      final syncId = (await dao.getFast(id))!.syncId;
      expect(await dao.deleteFast(id), 1);
      expect(await dao.getFasts(), isEmpty);
      expect(await dao.getOpenFast(), isNull);
      expect(await tombstones('fasts'), [syncId]);
    });
  });

  group('fast days', () {
    final monday = DateTime(2026, 11, 30);

    test('upsertFastingDay stores local midnight', () async {
      final id = await dao.upsertFastingDay(
        day: monday.add(const Duration(hours: 15, minutes: 20)),
        type: 'modified',
        kcalTarget: 500,
        status: 'done',
      );
      final row = (await dao.getFastingDay(monday))!;
      expect(row.id, id);
      expect(row.day, monday);
      expect(row.type, 'modified');
      expect(row.kcalTarget, 500);
      expect(row.status, 'done');
    });

    test('upsert on the same day replaces the live row in place', () async {
      final id = await dao.upsertFastingDay(
        day: monday,
        type: 'modified',
        kcalTarget: 500,
        status: 'done',
      );
      final syncId = (await dao.getFastingDay(monday))!.syncId;
      final again = await dao.upsertFastingDay(
        day: monday.add(const Duration(hours: 22)),
        type: 'water',
        kcalTarget: 0,
        status: 'broken',
        notes: 'dinner out',
      );
      expect(again, id);
      final rows = await dao.getFastingDays();
      expect(rows, hasLength(1));
      expect(rows.single.type, 'water');
      expect(rows.single.kcalTarget, 0);
      expect(rows.single.status, 'broken');
      expect(rows.single.notes, 'dinner out');
      expect(rows.single.syncId, syncId);
      expect(await tombstones('fasting_days'), isEmpty);
    });

    test('the database refuses a second live row for a day', () async {
      await dao.upsertFastingDay(
        day: monday,
        type: 'water',
        kcalTarget: 0,
        status: 'done',
      );
      await expectLater(
        db
            .into(db.fastingDays)
            .insert(FastingDaysCompanion.insert(day: monday, type: 'modified')),
        throwsA(anything),
      );
    });

    test('watchFastingDays filters by range, oldest first', () async {
      for (var d = 0; d < 7; d += 3) {
        await dao.upsertFastingDay(
          day: monday.add(Duration(days: d)),
          type: 'modified',
          kcalTarget: 500,
          status: 'done',
        );
      }
      final all = await dao.watchFastingDays().first;
      expect(all.map((r) => r.day.day), [30, 3, 6]);
      final week = await dao
          .watchFastingDays(
            from: monday,
            to: monday.add(const Duration(days: 6)),
          )
          .first;
      expect(week.map((r) => r.day.day), [30, 3]);
    });

    test('deleteFastingDay removes the row and leaves a tombstone', () async {
      final id = await dao.upsertFastingDay(
        day: monday,
        type: 'modified',
        kcalTarget: 600,
        status: 'skipped',
      );
      final syncId = (await dao.getFastingDay(monday))!.syncId;
      expect(await dao.deleteFastingDay(id), 1);
      expect(await dao.getFastingDays(), isEmpty);
      expect(await tombstones('fasting_days'), [syncId]);

      // The day can be logged again afterwards.
      await dao.upsertFastingDay(
        day: monday,
        type: 'water',
        kcalTarget: 0,
        status: 'done',
      );
      expect(await dao.getFastingDays(), hasLength(1));
    });
  });

  group('fasting schedule (UserProfileDao)', () {
    const schedule = FastingScheduleColumns(
      protocol: '16_8',
      targetMinutes: 960,
      startMinuteOfDay: 1200,
      fastDaysMask: 0x9, // Mon + Thu
      fastDayType: 'modified',
      fastDayKcal: 500,
    );

    test('no profile or no schedule reads as null (fasting off)', () async {
      expect(await db.userProfileDao.getFastingSchedule(), isNull);
      await db.userProfileDao.upsertProfile(
        const UserProfilesCompanion(name: Value('Sam')),
      );
      expect(await db.userProfileDao.getFastingSchedule(), isNull);
    });

    test('save creates the row, round-trips and anchors fast days', () async {
      final now = DateTime(2026, 12, 5, 9);
      await db.userProfileDao.saveFastingSchedule(schedule, now: now);
      final s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.protocol, '16_8');
      expect(s.targetMinutes, 960);
      expect(s.startMinuteOfDay, 1200);
      expect(s.fastDaysMask, 0x9);
      expect(s.fastDayType, 'modified');
      expect(s.fastDayKcal, 500);
      expect(s.calorieMode, isNull);
      expect(s.remindersEnabled, isTrue);
      expect(s.scheduleSince, now);
    });

    test('save keeps the other profile columns', () async {
      await db.userProfileDao.upsertProfile(
        const UserProfilesCompanion(
          name: Value('Sam'),
          fitnessGoal: Value('lose'),
          weightKg: Value(82.5),
        ),
      );
      final syncId = (await db.userProfileDao.getProfile())!.syncId;
      await db.userProfileDao.saveFastingSchedule(schedule);
      final p = (await db.userProfileDao.getProfile())!;
      expect(p.name, 'Sam');
      expect(p.fitnessGoal, 'lose');
      expect(p.weightKg, 82.5);
      expect(p.syncId, syncId);
    });

    test('scheduleSince moves only when the fast days change', () async {
      final first = DateTime(2026, 12, 1, 9);
      await db.userProfileDao.saveFastingSchedule(schedule, now: first);

      // A timed-fast-only change keeps the anchor.
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(
          protocol: '18_6',
          targetMinutes: 1080,
          startMinuteOfDay: 1140,
          fastDaysMask: 0x9,
          fastDayType: 'modified',
          fastDayKcal: 500,
          remindersEnabled: false,
        ),
        now: DateTime(2026, 12, 3),
      );
      var s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.scheduleSince, first);
      expect(s.protocol, '18_6');
      expect(s.remindersEnabled, isFalse);

      // New fast days move it.
      final later = DateTime(2026, 12, 5, 9);
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(
          protocol: '18_6',
          targetMinutes: 1080,
          fastDaysMask: 0x9,
          fastDayType: 'modified',
          fastDayKcal: 500,
          calorieMode: 'extra',
        ),
        now: later,
      );
      s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.scheduleSince, later);
      expect(s.calorieMode, 'extra');

      // A timed-fast-only schedule has no anchor.
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(protocol: '16_8', targetMinutes: 960),
      );
      expect(
        (await db.userProfileDao.getFastingSchedule())!.scheduleSince,
        isNull,
      );
    });

    test('clearFastingSchedule turns fasting off and keeps logs', () async {
      await db.userProfileDao.saveFastingSchedule(schedule);
      await dao.startFast(startedAt: t0, targetMinutes: 960, protocol: '16_8');
      await db.userProfileDao.clearFastingSchedule();
      expect(await db.userProfileDao.getFastingSchedule(), isNull);
      expect(await dao.getFasts(), hasLength(1));
    });
  });

  group('providers', () {
    test('expose the rows and follow writes', () async {
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final ticks = <int>[];
      container.listen(
        dataChangesProvider(DataScope.fasting),
        (_, next) => next.whenData(ticks.add),
        fireImmediately: true,
      );
      container.listen(openFastProvider, (_, _) {});
      container.listen(fastsProvider, (_, _) {});
      container.listen(fastingDaysProvider, (_, _) {});
      container.listen(fastingScheduleProvider, (_, _) {});

      expect(await container.read(openFastProvider.future), isNull);
      expect(await container.read(fastingScheduleProvider.future), isNull);

      final id = await dao.startFast(
        startedAt: t0,
        targetMinutes: 960,
        protocol: '16_8',
      );
      await dao.upsertFastingDay(
        day: DateTime(2026, 11, 30),
        type: 'water',
        kcalTarget: 0,
        status: 'done',
      );
      await db.userProfileDao.saveFastingSchedule(
        const FastingScheduleColumns(protocol: '16_8', targetMinutes: 960),
      );
      await pumpEventQueue();

      expect(container.read(openFastProvider).value?.id, id);
      expect(container.read(fastsProvider).value, hasLength(1));
      expect(container.read(fastingDaysProvider).value, hasLength(1));
      expect(
        await container.read(
          fastingDaysInRangeProvider((
            from: DateTime(2026, 12, 1),
            to: DateTime(2026, 12, 8),
          )).future,
        ),
        isEmpty,
      );
      expect(container.read(fastingScheduleProvider).value?.protocol, '16_8');
      expect(ticks, isNotEmpty, reason: 'DataScope.fasting ticks on writes');
    });
  });
}
