import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/fasting_dao.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_actions.dart';

/// `FastingActions` (fasting F4): the DB-only writes behind the Fasting
/// screen and its sheets.
void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late FastingActions actions;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    actions = container.read(fastingActionsProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> saveSchedule({
    FastingProtocol? protocol = FastingProtocol.eighteenSix,
    int? targetMinutes,
    int mask = 0,
    FastDayType? type,
    int? kcal,
    DateTime? now,
  }) => actions.saveSchedule(
    FastingSchedule(
      protocol: protocol,
      targetMinutes: targetMinutes,
      startMinuteOfDay: 20 * 60,
      fastDaysMask: mask,
      fastDayType: type,
      fastDayKcal: kcal,
    ),
    now: now,
  );

  group('startFast', () {
    test('uses the schedule protocol and its length by default', () async {
      await saveSchedule();
      final id = await actions.startFast(at: DateTime(2026, 12, 4, 20));
      final row = (await db.fastingDao.getFast(id))!;
      expect(row.protocol, '18_6');
      expect(row.targetMinutes, 18 * 60);
      expect(row.startedAt, DateTime(2026, 12, 4, 20));
      expect(row.endedAt, isNull);
    });

    test('uses a custom schedule target', () async {
      await saveSchedule(
        protocol: FastingProtocol.custom,
        targetMinutes: 30 * 60,
      );
      final id = await actions.startFast();
      final row = (await db.fastingDao.getFast(id))!;
      expect(row.protocol, 'custom');
      expect(row.targetMinutes, 30 * 60);
    });

    test('a given protocol brings its own length', () async {
      await saveSchedule();
      final id = await actions.startFast(protocol: FastingProtocol.omad);
      final row = (await db.fastingDao.getFast(id))!;
      expect(row.protocol, 'omad');
      expect(row.targetMinutes, 23 * 60);
    });

    test('without a schedule it starts a 16 h fast', () async {
      final id = await actions.startFast();
      final row = (await db.fastingDao.getFast(id))!;
      expect(row.protocol, '16_8');
      expect(row.targetMinutes, 16 * 60);
    });

    test('refuses a second running fast', () async {
      await actions.startFast();
      expect(actions.startFast(), throwsA(isA<FastAlreadyRunningException>()));
    });
  });

  group('endFast', () {
    final start = DateTime(2026, 12, 4, 20);

    test('a fast ended within its first minute is deleted', () async {
      final id = await actions.startFast(at: start);
      final result = await actions.endFast(
        id,
        at: start.add(const Duration(seconds: 59)),
      );
      expect(result, EndFastResult.discarded);
      expect(await db.fastingDao.getFast(id), isNull);
      expect(await db.fastingDao.getFasts(), isEmpty);
    });

    test('a fast ended before it started is deleted too', () async {
      final id = await actions.startFast(at: start);
      final result = await actions.endFast(
        id,
        at: start.subtract(const Duration(minutes: 5)),
      );
      expect(result, EndFastResult.discarded);
      expect(await db.fastingDao.getFasts(), isEmpty);
    });

    test('a fast of a minute or more is saved', () async {
      final id = await actions.startFast(at: start);
      final end = start.add(const Duration(minutes: 1));
      final result = await actions.endFast(id, at: end);
      expect(result, EndFastResult.saved);
      expect((await db.fastingDao.getFast(id))!.endedAt, end);
      expect(await db.fastingDao.getOpenFast(), isNull);
    });

    test('a missing fast reports missing', () async {
      expect(await actions.endFast(42), EndFastResult.missing);
    });
  });

  group('editFast and deleteFast', () {
    test('rewrites times, target and notes', () async {
      final id = await actions.startFast(at: DateTime(2026, 12, 4, 20));
      await actions.endFast(id, at: DateTime(2026, 12, 5, 12));
      await actions.editFast(
        id,
        startedAt: DateTime(2026, 12, 4, 19, 30),
        endedAt: DateTime(2026, 12, 5, 12, 15),
        targetMinutes: 17 * 60,
        notes: '  felt fine ',
      );
      final row = (await db.fastingDao.getFast(id))!;
      expect(row.startedAt, DateTime(2026, 12, 4, 19, 30));
      expect(row.endedAt, DateTime(2026, 12, 5, 12, 15));
      expect(row.targetMinutes, 17 * 60);
      expect(row.notes, 'felt fine');

      await actions.editFast(
        id,
        startedAt: row.startedAt,
        endedAt: row.endedAt,
        targetMinutes: row.targetMinutes,
        notes: '   ',
      );
      expect((await db.fastingDao.getFast(id))!.notes, isNull);
    });

    test('keeps a running fast running', () async {
      final id = await actions.startFast(at: DateTime(2026, 12, 4, 20));
      await actions.editFast(
        id,
        startedAt: DateTime(2026, 12, 4, 21),
        endedAt: null,
        targetMinutes: 16 * 60,
      );
      final open = await db.fastingDao.getOpenFast();
      expect(open?.id, id);
      expect(open?.startedAt, DateTime(2026, 12, 4, 21));
    });

    test('refuses an end that is not after the start', () async {
      final id = await actions.startFast(at: DateTime(2026, 12, 4, 20));
      expect(
        actions.editFast(
          id,
          startedAt: DateTime(2026, 12, 4, 20),
          endedAt: DateTime(2026, 12, 4, 20),
          targetMinutes: 16 * 60,
        ),
        throwsArgumentError,
      );
    });

    test('deleteFast removes the row', () async {
      final id = await actions.startFast();
      await actions.deleteFast(id);
      expect(await db.fastingDao.getFasts(), isEmpty);
    });
  });

  group('logFastDay', () {
    final monday = DateTime(2026, 11, 30, 9);

    test('takes type and kcal from the schedule', () async {
      await saveSchedule(mask: 0x09, type: FastDayType.modified, kcal: 600);
      await actions.logFastDay(monday, FastDayStatus.done);
      final row = (await db.fastingDao.getFastingDay(monday))!;
      expect(row.day, DateTime(2026, 11, 30));
      expect(row.type, 'modified');
      expect(row.kcalTarget, 600);
      expect(row.status, 'done');
    });

    test('broken then done keeps one row and its type', () async {
      await saveSchedule(mask: 0x01, type: FastDayType.water);
      await actions.logFastDay(monday, FastDayStatus.broken);
      await actions.logFastDay(monday, FastDayStatus.done);
      final rows = await db.fastingDao.getFastingDays();
      expect(rows, hasLength(1));
      expect(rows.single.type, 'water');
      expect(rows.single.kcalTarget, 0);
      expect(rows.single.status, 'done');
    });

    test('an unplanned day without a schedule is a 500 kcal day', () async {
      await actions.logFastDay(monday, FastDayStatus.done);
      final row = (await db.fastingDao.getFastingDay(monday))!;
      expect(row.type, 'modified');
      expect(row.kcalTarget, kDefaultModifiedFastDayKcal);
    });

    test('deleteFastDay removes the log', () async {
      final id = await actions.logFastDay(monday, FastDayStatus.skipped);
      await actions.deleteFastDay(id);
      expect(await db.fastingDao.getFastingDays(), isEmpty);
    });
  });

  group('saveSchedule', () {
    final first = DateTime(2026, 12, 1, 9);
    final later = DateTime(2026, 12, 3, 9);

    test('writes the columns through the profile DAO', () async {
      await saveSchedule(
        mask: 0x09,
        type: FastDayType.modified,
        kcal: 600,
        now: first,
      );
      final s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.protocol, '18_6');
      expect(s.targetMinutes, isNull);
      expect(s.startMinuteOfDay, 20 * 60);
      expect(s.fastDaysMask, 0x09);
      expect(s.fastDayType, 'modified');
      expect(s.fastDayKcal, 600);
      expect(s.calorieMode, 'rebank');
      expect(s.scheduleSince, first);
      expect(s.remindersEnabled, isTrue);
    });

    test('moves the since anchor only when the fast days change', () async {
      await saveSchedule(mask: 0x09, type: FastDayType.modified, now: first);
      // A new timed protocol leaves the fast days, and the anchor, alone.
      await saveSchedule(
        protocol: FastingProtocol.sixteenEight,
        mask: 0x09,
        type: FastDayType.modified,
        now: later,
      );
      var s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.protocol, '16_8');
      expect(s.scheduleSince, first);

      // Another fast day moves it.
      await saveSchedule(mask: 0x0b, type: FastDayType.modified, now: later);
      s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.scheduleSince, later);
    });

    test('a water day stores no kcal', () async {
      await saveSchedule(mask: 0x01, type: FastDayType.water, kcal: 600);
      final s = (await db.userProfileDao.getFastingSchedule())!;
      expect(s.fastDayType, 'water');
      expect(s.fastDayKcal, isNull);
    });

    test('a schedule that plans nothing clears it', () async {
      await saveSchedule(mask: 0x01, type: FastDayType.modified);
      await saveSchedule(protocol: null);
      expect(await db.userProfileDao.getFastingSchedule(), isNull);
    });

    test('clearSchedule turns fasting off and keeps the logs', () async {
      await saveSchedule();
      final id = await actions.startFast();
      await actions.clearSchedule();
      expect(await db.userProfileDao.getFastingSchedule(), isNull);
      expect((await db.fastingDao.getFast(id)), isNotNull);
    });
  });
}
