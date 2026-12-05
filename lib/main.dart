import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/app_database.dart';
import 'database/daos/fasting_mappers.dart';
import 'models/fasting.dart';
import 'providers/database_provider.dart';
import 'providers/fasting_notifications_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/weight_goal_providers.dart';
import 'screens/shell_screen.dart';
import 'screens/settings/program_list_screen.dart';
import 'services/feature_flags.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';

/// A short timeout applied to non-critical native/plugin calls during
/// startup so a hung platform channel can never leave the app stuck on the
/// splash spinner forever.
const _nonCriticalStepTimeout = Duration(seconds: 5);

/// Outcome of [runAppStartup]. Startup only ever reports [fatalError] when
/// the local database itself cannot be opened/migrated — every other step
/// is non-critical and swallows its own errors so the app can always boot.
class StartupResult {
  final bool success;
  final Object? fatalError;

  const StartupResult.ready()
      : success = true,
        fatalError = null;

  const StartupResult.fatal(Object error)
      : success = false,
        fatalError = error;
}

/// Runs the full app-startup sequence. Extracted from [_AppStartupState] so
/// it can be exercised directly in tests via a plain [ProviderContainer]
/// instead of a full widget tree.
///
/// Every non-critical step below (audio context, notifications init,
/// first-launch seeding, the feature-flag preload, the fasting notification
/// sync, weigh-in reminder reschedule) is wrapped in its
/// own try/catch so a single failure can never abort the others or block
/// the app from reaching [ShellScreen] — this is what caused the
/// production "infinite spinner" bug (an unguarded async chain where any
/// throw meant `_ready` was never set). Only a database open/migration
/// failure is treated as fatal.
Future<StartupResult> runAppStartup(ProviderContainer container) async {
  // (a) Configure audio to play in background (when app is locked/backgrounded).
  try {
    await AudioPlayer.global
        .setAudioContext(AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: {AVAudioSessionOptions.mixWithOthers},
          ),
          android: AudioContextAndroid(
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gain,
            contentType: AndroidContentType.sonification,
            isSpeakerphoneOn: false,
            stayAwake: true,
          ),
        ))
        .timeout(_nonCriticalStepTimeout);
  } catch (e) {
    debugPrint('Startup: audio context setup failed (non-fatal): $e');
  }

  // (b) Notifications init — non-critical.
  try {
    await NotificationService.init().timeout(_nonCriticalStepTimeout);
  } catch (e) {
    debugPrint('Startup: NotificationService.init failed (non-fatal): $e');
  }

  // Critical: the database must open and migrate cleanly, or the app is
  // genuinely unusable — this is the one case where we surface an error
  // screen instead of booting into a broken state.
  final db = container.read(databaseProvider);
  try {
    // Forces any pending schema migration to run now, on startup, rather
    // than on whatever screen happens to touch the DB first.
    await db.ensureOpen();
  } catch (e) {
    debugPrint('Startup: database open/migration failed (fatal): $e');
    return StartupResult.fatal(e);
  }

  // First-launch seeding (exercises + muscles) — non-critical. If it
  // throws partway, don't hang and don't set the "seeded" flag, so it
  // simply retries on the next launch.
  //
  // Seeds when the database has no catalog, whatever the flag says: the flag
  // lives in SharedPreferences and can outlive a cleared or restored
  // database (#46). The flag still forces one sync on installs that predate
  // catalog v2. Don't re-run the sync for catalog updates: it renames catalog
  // exercises back and resets their muscles, undoing user edits; ship catalog
  // changes as a migration step instead.
  try {
    final prefs = await SharedPreferences.getInstance();
    final globalCatalogSeeded =
        prefs.getBool('global_catalog_seeded_v2') ?? false;

    if (!globalCatalogSeeded || !await db.exercisesDao.hasGlobalCatalog()) {
      await db.exercisesDao.syncGlobalCatalogV1();
      await prefs.setBool('global_catalog_seeded_v2', true);
    }

    final globalCatalogDeduped =
        prefs.getBool('global_catalog_dedup_v2') ?? false;
    if (!globalCatalogDeduped) {
      await db.exercisesDao.deduplicateLegacyExercisesV1();
      await prefs.setBool('global_catalog_dedup_v1', true);
      await prefs.setBool('global_catalog_dedup_v2', true);
    }
  } catch (e) {
    debugPrint(
      'Startup: first-launch seeding failed, will retry next launch (non-fatal): $e',
    );
  }

  // Feature flags: load the saved values before the first frame, so screens
  // and the fasting sync below see the real flags instead of all-off. On a
  // timeout the flags read off until they load, and everything that watches
  // them catches up then.
  try {
    await container
        .read(featureFlagsProvider.notifier)
        .ready
        .timeout(_nonCriticalStepTimeout);
  } catch (e) {
    debugPrint('Startup: feature flag preload failed (non-fatal): $e');
  }

  // Fasting notifications (fasting spec §7): one sync from the DB now, then
  // fastingNotificationsProvider keeps them in step with the data for the
  // app's life. With the flag off, both are cancelled. The sync is queued
  // before the provider is listened to, so the provider's newer data always
  // lands last.
  try {
    final flagOn = container.read(featureEnabledProvider(AppFeature.fasting));
    FastingSchedule? schedule;
    FastSpan? openFast;
    if (flagOn) {
      schedule = (await db.userProfileDao
              .getFastingSchedule()
              .timeout(_nonCriticalStepTimeout))
          ?.toModel();
      openFast = (await db.fastingDao
              .getOpenFast()
              .timeout(_nonCriticalStepTimeout))
          ?.toModel();
    }
    unawaited(
      syncFastingNotifications(
        flagOn: flagOn,
        schedule: schedule,
        openFast: openFast,
        now: DateTime.now(),
      ).timeout(_nonCriticalStepTimeout).catchError((Object e) {
        debugPrint('Startup: fasting notification sync failed (non-fatal): $e');
        return FastingNotificationPlan.none;
      }),
    );
  } catch (e) {
    debugPrint('Startup: fasting notification sync failed (non-fatal): $e');
  }
  try {
    container.listen(fastingNotificationsProvider, (_, _) {});
  } catch (e) {
    debugPrint('Startup: fasting notification listener failed (non-fatal): $e');
  }

  // Snapshot saved supplement & flash workout reminders while DB is open so
  // background notification scheduling never races with test DB teardown.
  List<DailyTask> savedTasks = const [];
  List<WodTemplate> savedFlashWorkouts = const [];
  int maxHistoricalTaskId = 0;
  bool sweepLegacyReminderIds = false;
  try {
    savedTasks = await db.dailyTasksDao.getAllTasks();
    savedFlashWorkouts = await db.programsDao.getFlashWorkouts();
    final prefs = await SharedPreferences.getInstance();
    final sweptOnce = prefs.getBool('orphaned_task_alarms_swept_v1') ?? false;
    // Reminder IDs moved to non-overlapping ranges (#40); clear the old ones
    // once.
    sweepLegacyReminderIds =
        !(prefs.getBool('legacy_reminder_ids_swept_v1') ?? false);
    final dbMaxId = await db.dailyTasksDao.getMaxHistoricalTaskId();
    // On first upgrade launch, sweep at least IDs 1..30 in AlarmManager even if
    // sqlite_sequence was empty/reset; thereafter sweep 1..dbMaxId.
    maxHistoricalTaskId =
        (!sweptOnce || sweepLegacyReminderIds) && dbMaxId < 30 ? 30 : dbMaxId;
  } catch (e) {
    debugPrint('Startup: reading saved reminders failed (non-fatal): $e');
  }

  // (c) Re-sync all saved supplement, flash workout, and weigh-in reminders
  // (plus purge orphaned alarms from deleted tasks) off the critical boot path.
  unawaited(() async {
    try {
      await NotificationService.rescheduleAllSavedReminders(
        tasks: savedTasks,
        flashWorkouts: savedFlashWorkouts,
        maxHistoricalTaskId: maxHistoricalTaskId,
        sweepLegacyIds: sweepLegacyReminderIds,
      ).timeout(_nonCriticalStepTimeout);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('orphaned_task_alarms_swept_v1', true);
      await prefs.setBool('legacy_reminder_ids_swept_v1', true);
    } catch (e) {
      debugPrint(
        'Startup: supplement/flash reminder reschedule failed (non-fatal): $e',
      );
    }
    try {
      await container
          .read(weightGoalActionsProvider)
          .rescheduleReminder()
          .timeout(_nonCriticalStepTimeout);
    } catch (e) {
      debugPrint(
        'Startup: weigh-in reminder reschedule failed (non-fatal): $e',
      );
    }
  }());

  return const StartupResult.ready();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Pre-load theme prefs so ThemeNotifier starts with the correct state —
  // avoids a dark→light flash on apps that have saved light mode.
  final prefs = await SharedPreferences.getInstance();
  final initialTheme = ThemeNotifier.preload(prefs);

  // Draw under the status bar and the system navigation (gesture bar or
  // buttons), as Instagram does. Never awaited: startup must not hang.
  unawaited(
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
    ).catchError((Object _) {}),
  );

  runApp(
    ProviderScope(
      overrides: [
        themeProvider.overrideWith(() => ThemeNotifier(initialTheme)),
      ],
      child: const WorkoutTrackerApp(),
    ),
  );
}

class WorkoutTrackerApp extends ConsumerWidget {
  const WorkoutTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeProvider);
    return MaterialApp(
      title: 'Overload',
      debugShowCheckedModeBanner: false,
      theme: AppThemeData.light(themeState.accent),
      darkTheme: AppThemeData.dark(themeState.accent, themeState.background),
      themeMode: themeState.brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      // Clear system bars with icons in the theme's contrast, and no scrim
      // behind three-button navigation, so content reaches the screen edge.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: _systemBars(Theme.of(context).brightness),
        child: child!,
      ),
      home: const _AppStartup(),
      routes: {
        '/program-setup': (_) => const ProgramListScreen(autoPromptCreate: true),
      },
    );
  }
}

/// Transparent status and navigation bars with no contrast scrim, icons
/// light on the dark theme and dark on the light one.
SystemUiOverlayStyle _systemBars(Brightness brightness) {
  const clear = Color(0x00000000);
  final icons = brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: clear,
    statusBarIconBrightness: icons,
    statusBarBrightness: brightness,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: clear,
    systemNavigationBarDividerColor: clear,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

// Handles first-launch seeding before showing the main UI
class _AppStartup extends ConsumerStatefulWidget {
  const _AppStartup();

  @override
  ConsumerState<_AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends ConsumerState<_AppStartup> {
  bool _ready = false;
  Object? _fatalError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final result = await runAppStartup(container);
    // Guarantee we always resolve out of the spinner state, one way or the
    // other — there is no code path that leaves it spinning forever.
    if (!mounted) return;
    setState(() {
      _ready = result.success;
      _fatalError = result.fatalError;
    });
  }

  void _retry() {
    setState(() {
      _ready = false;
      _fatalError = null;
    });
    _initialize();
  }

  @override
  Widget build(BuildContext context) {
    if (_fatalError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 16),
                const Text(
                  'Overload couldn\'t start.',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  '$_fatalError',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(onPressed: _retry, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }
    if (!_ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return const ShellScreen();
  }
}
