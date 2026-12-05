import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/fasting_mappers.dart';
import 'package:workout_tracker/database/daos/user_profile_dao.dart';
import 'package:workout_tracker/models/fasting.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/providers/fasting_providers.dart';
import 'package:workout_tracker/services/feature_flags.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Keeps [provider] alive and waits for the streams under it to settle.
  Future<T> settle<T>(ProviderListenable<T> provider) async {
    container.listen(provider, (_, _) {}, fireImmediately: true);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(provider);
  }

  group('mappers', () {
    test(
      'a fast row maps onto FastSpan, unknown protocol reads as custom',
      () async {
        final id = await db.fastingDao.startFast(
          startedAt: DateTime(2026, 12, 1, 20),
          targetMinutes: 16 * 60,
          protocol: '16_8',
        );
        final row = (await db.fastingDao.getFast(id))!;
        final span = row.toModel();
        expect(span.id, id);
        expect(span.protocol, FastingProtocol.sixteenEight);
        expect(span.targetMinutes, 960);
        expect(span.isOpen, isTrue);

        final odd = row.copyWith(protocol: 'from_the_future').toModel();
        expect(odd.protocol, FastingProtocol.custom);
      },
    );

    test('a fasting_days row maps onto FastDayLog', () async {
      await db.fastingDao.upsertFastingDay(
        day: DateTime(2026, 12, 3, 15),
        type: 'water',
        kcalTarget: 0,
        status: 'broken',
      );
      final log = (await db.fastingDao.getFastingDays()).single.toModel();
      expect(log.day, DateTime(2026, 12, 3));
      expect(log.type, FastDayType.water);
      expect(log.status, FastDayStatus.broken);
    });

    test('schedule columns map onto FastingSchedule, unset is null', () {
      expect(const FastingScheduleColumns().toModel(), isNull);
      final s = const FastingScheduleColumns(
        protocol: '18_6',
        fastDaysMask: 0x09, // Mon + Thu
        fastDayType: 'modified',
        fastDayKcal: 600,
        calorieMode: 'extra',
      ).toModel()!;
      expect(s.protocol, FastingProtocol.eighteenSix);
      expect(s.fastDaysPerWeek, 2);
      expect(s.plannedFastDayKcal, 600);
      expect(s.calorieMode, FastingCalorieMode.extra);
    });
  });

  group('fastingNowProvider', () {
    test(
      'is FastingOff while the flag is off, even with a fast running',
      () async {
        await db.fastingDao.startFast(
          startedAt: DateTime.now().subtract(const Duration(hours: 3)),
          targetMinutes: 16 * 60,
          protocol: '16_8',
        );
        expect(await settle(fastingNowProvider), isA<FastingOff>());
      },
    );

    test('reports the running fast once the flag is on', () async {
      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, true);
      await db.fastingDao.startFast(
        startedAt: DateTime.now().subtract(const Duration(hours: 3)),
        targetMinutes: 16 * 60,
        protocol: '16_8',
      );
      final now = await settle(fastingNowProvider);
      expect(now, isA<FastingActive>());
      final active = now as FastingActive;
      expect(active.target, const Duration(hours: 16));
      expect(active.elapsed.inMinutes, closeTo(180, 1));
    });
  });
}
