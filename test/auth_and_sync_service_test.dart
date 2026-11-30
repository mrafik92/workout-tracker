import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/data/global_exercise_catalog.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/models/exercise_muscle_seed.dart';
import 'package:workout_tracker/providers/auth_providers.dart';
import 'package:workout_tracker/screens/auth/auth_landing_screen.dart';
import 'package:workout_tracker/services/sync_service.dart';

class _InMemoryRemoteTransport implements RemoteSyncTransport {
  String? _uid;
  final Map<String, Map<String, Map<String, dynamic>>> tables = {};

  _InMemoryRemoteTransport(this._uid);

  set userId(String? v) => _uid = v;

  @override
  String? get currentUserId => _uid;

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String onConflict = 'sync_id',
  }) async {
    final store = tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      final copy = Map<String, dynamic>.from(r);
      final syncId = copy['sync_id'] as String;
      store[syncId] = copy;
    }
  }

  @override
  Future<void> deleteBySyncIds(String table, List<String> syncIds) async {
    final store = tables[table];
    if (store == null) return;
    for (final id in syncIds) {
      store.remove(id);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUpdatedSince(
    String table,
    DateTime? sinceUtc,
  ) async {
    final store = tables[table];
    if (store == null) return const [];
    final uid = _uid;
    final filtered = store.values.where((r) {
      final rowUid = r['user_id'] as String?;
      if (rowUid != null && rowUid != uid) return false;
      if (sinceUtc == null) return true;
      final iso = r['updated_at'] as String?;
      final dt = iso != null ? DateTime.tryParse(iso)?.toUtc() : null;
      return dt != null && dt.isAfter(sinceUtc.toUtc());
    }).toList();
    return filtered;
  }
}

class _NoopNotifications extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> cancel(int id) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterLocalNotificationsPlatform.instance = _NoopNotifications();
  });

  group('SyncService offline-first multi-device round-trip', () {
    test('claims pre-login local data, keeps global catalog un-owned, syncs to second device, propagates deletes, and clears cleanly on sign-out', () async {
      final cloud = _InMemoryRemoteTransport('user-uuid-1');

      // ── Device A: Existing offline install with workouts, custom exercise, program, supplement ──
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(dbA.close);
      await dbA.exercisesDao.syncGlobalCatalogV1();

      final bench = (await dbA.exercisesDao.getAllExercises())
          .firstWhere((e) => e.name == 'Bench Press');

      // Pre-login custom exercise + muscle
      final customExId = await dbA.exercisesDao.insertExercise(
        ExercisesCompanion.insert(name: 'Viking Press Machine'),
      );
      await dbA.exercisesDao.setMusclesForExercise(
        customExId,
        const [ExerciseMuscleSeed.primary('Front Delts')],
      );

      // Pre-login Program -> Phase -> WOD -> TemplateExercise
      final progId = await dbA.programsDao.insertProgram(
        ProgramsCompanion.insert(name: 'Strength Block', status: const Value(0)),
      );
      final phaseId = await dbA.programsDao.insertPhase(
        ProgramPhasesCompanion.insert(
          programId: progId,
          phaseNumber: 1,
          name: 'Accumulation',
          durationWeeks: 4,
        ),
      );
      final wodId = await dbA.programsDao.insertWodTemplate(
        WodTemplatesCompanion.insert(
          phaseId: Value(phaseId),
          wodNumber: 1,
          name: 'Upper Heavy',
        ),
      );
      await dbA.programsDao.insertWodTemplateExercise(
        WodTemplateExercisesCompanion.insert(
          wodTemplateId: wodId,
          exerciseId: customExId,
          sortOrder: 0,
          targetSets: const Value(3),
          targetRir: const Value(2.0),
        ),
      );

      // Pre-login WorkoutSession + Sets (1 on global Bench Press, 1 on custom Viking Press)
      final sessionId = await dbA.sessionsDao.insertSession(
        WorkoutSessionsCompanion.insert(
          date: DateTime.utc(2026, 11, 29, 18, 0),
          workoutName: 'Upper Heavy',
          wodTemplateId: Value(wodId),
        ),
      );
      await dbA.setsDao.insertSet(
        WorkoutSetsCompanion.insert(
          sessionId: sessionId,
          exerciseId: bench.id,
          setNumber: 1,
          weightKg: 100.0,
          reps: 5,
          rir: const Value(1.5),
        ),
      );
      await dbA.setsDao.insertSet(
        WorkoutSetsCompanion.insert(
          sessionId: sessionId,
          exerciseId: customExId,
          setNumber: 1,
          weightKg: 70.0,
          reps: 8,
        ),
      );

      // Pre-login Supplement
      final creatineId = await dbA.dailyTasksDao.insertTask(
        DailyTasksCompanion.insert(
          name: 'Creatine',
          dose: const Value('5g'),
        ),
      );

      final syncA = SyncService(db: dbA, transport: cloud);
      addTearDown(syncA.dispose);
      await syncA.attach();

      final okA = await syncA.syncNow();
      expect(okA, isTrue);
      expect(syncA.state.phase, SyncPhase.synced);

      // Global catalog exercises were NOT uploaded as user-owned; only custom exercise was!
      expect(cloud.tables['exercises']!.values.length, 1);
      expect(
        cloud.tables['exercises']!.values.single['name'],
        'Viking Press Machine',
      );
      expect(cloud.tables['workout_sets']!.values.length, 2);

      // ── Device B: Fresh install signs into same account and pulls everything ──
      SharedPreferences.setMockInitialValues({});
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(dbB.close);
      await dbB.exercisesDao.syncGlobalCatalogV1();

      final syncB = SyncService(db: dbB, transport: cloud);
      addTearDown(syncB.dispose);
      await syncB.attach();

      final okB = await syncB.syncNow();
      expect(okB, isTrue);

      final allExB = await dbB.exercisesDao.getAllExercises();
      expect(allExB.length, kGlobalExerciseCatalog.length + 1);
      final vikingB =
          allExB.firstWhere((e) => e.name == 'Viking Press Machine');
      final vikingMusclesB =
          await dbB.exercisesDao.getMusclesForExercise(vikingB.id);
      expect(vikingMusclesB.single.muscle, 'Front Delts');

      final progsB = await dbB.programsDao.getAllPrograms();
      expect(progsB.single.name, 'Strength Block');

      final sessionsB = await dbB.sessionsDao.getAllSessions();
      expect(sessionsB, hasLength(1));
      final setsB = await dbB.setsDao.getSetsForSession(sessionsB.single.id);
      expect(setsB, hasLength(2));
      expect(setsB.map((s) => s.weightKg).toSet(), equals({100.0, 70.0}));

      final tasksB = await dbB.dailyTasksDao.getAllTasks();
      expect(tasksB.single.name, 'Creatine');

      // ── Delete propagation via SQLite AFTER DELETE tombstone trigger ──
      await dbA.dailyTasksDao.deleteTask(creatineId);
      SharedPreferences.setMockInitialValues({});
      await syncA.syncNow();
      expect(cloud.tables['daily_tasks'] ?? {}, isEmpty);

      // ── Sign-out wipe preserves global catalog and clears user rows ──
      await syncA.clearLocalUserDataOnSignOut();
      expect(await dbA.sessionsDao.getAllSessions(), isEmpty);
      expect(await dbA.programsDao.getAllPrograms(), isEmpty);
      expect(
        (await dbA.exercisesDao.getAllExercises()).length,
        kGlobalExerciseCatalog.length,
      );
    });
  });

  group('AuthLandingScreen UI', () {
    testWidgets('renders StrengthMaxxing wordmark, Google below Email, Forgot Password sheet, and Continue offline', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AuthLandingScreen(),
          ),
        ),
      );

      // Two-tone StrengthMaxxing RichText + Sign In / Create Account + Google below Email
      expect(find.byType(AuthLandingScreen), findsOneWidget);
      expect(find.text('Sign In'), findsWidgets);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);

      // Verify Google button sits visually BELOW the Email field
      final emailY = tester.getTopLeft(find.text('Email')).dy;
      final googleY = tester.getTopLeft(find.text('Continue with Google')).dy;
      expect(googleY, greaterThan(emailY));

      // Open Forgot Password sheet
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset Password'), findsOneWidget);
      expect(find.text('Send Reset Code'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Tap Continue offline
      expect(container.read(continueOfflineProvider), isFalse);
      await tester.tap(find.textContaining('Continue offline'));
      await tester.pumpAndSettle();
      expect(container.read(continueOfflineProvider), isTrue);
    });
  });
}
