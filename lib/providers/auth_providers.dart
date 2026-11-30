import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_config.dart';
import '../services/sync_service.dart';
import 'database_provider.dart';
import 'exercise_providers.dart';
import 'flash_workouts_providers.dart';
import 'next_workout_provider.dart';
import 'program_providers.dart';
import 'session_providers.dart';
import 'user_profile_provider.dart';

const String kContinueOfflinePrefKey = 'auth_continue_offline';

/// Reactive stream of the currently authenticated Supabase [User] (or `null`
/// when signed out / running without Supabase configured).
final authUserProvider = StreamProvider<User?>((ref) {
  final client = SupabaseConfig.clientOrNull;
  if (client == null) {
    return Stream<User?>.value(null);
  }
  final controller = StreamController<User?>();
  controller.add(client.auth.currentUser);
  final sub = client.auth.onAuthStateChange.listen((state) {
    controller.add(state.session?.user);
  });
  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Tracks whether the user chose "Continue offline" on the landing screen.
class ContinueOfflineNotifier extends StateNotifier<bool> {
  ContinueOfflineNotifier([super.initial = false]);

  static bool preload(SharedPreferences prefs) =>
      prefs.getBool(kContinueOfflinePrefKey) ?? false;

  Future<void> setContinueOffline(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kContinueOfflinePrefKey, value);
  }
}

final continueOfflineProvider =
    StateNotifierProvider<ContinueOfflineNotifier, bool>(
  (_) => ContinueOfflineNotifier(),
);

class SyncStateNotifier extends StateNotifier<SyncState> {
  SyncStateNotifier() : super(const SyncState());

  void update(SyncState next) => state = next;
}

final syncStateProvider = StateNotifierProvider<SyncStateNotifier, SyncState>(
  (_) => SyncStateNotifier(),
);

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(databaseProvider);
  final stateNotifier = ref.read(syncStateProvider.notifier);
  final service = SyncService(
    db: db,
    onStateChanged: stateNotifier.update,
  );
  unawaited(service.attach());
  ref.onDispose(service.dispose);

  ref.listen<AsyncValue<User?>>(authUserProvider, (prev, next) {
    final prevUid = prev?.valueOrNull?.id;
    final nextUid = next.valueOrNull?.id;
    if (nextUid != null && nextUid != prevUid) {
      unawaited(() async {
        final ok = await service.syncNow();
        if (ok) {
          invalidateAllWorkoutProviders(ref);
        }
      }());
    }
  }, fireImmediately: true);

  return service;
});

void invalidateAllWorkoutProviders(Ref ref) {
  ref.invalidate(exercisesProvider);
  ref.invalidate(activeProgramProvider);
  ref.invalidate(nextWodProvider);
  ref.invalidate(allCurrentPhaseWodsProvider);
  ref.invalidate(flashWorkoutsProvider);
  ref.invalidate(sessionHistoryProvider);
  ref.invalidate(allSessionStatsProvider);
  ref.invalidate(personalRecordsProvider);
  ref.invalidate(userProfileProvider);
}
