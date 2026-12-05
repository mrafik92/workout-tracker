import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../providers/daily_tasks_providers.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/fasting_providers.dart';
import '../../providers/flash_workouts_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/program_providers.dart';
import '../../providers/session_providers.dart';
import '../../providers/theme_provider.dart';
import '../../providers/user_profile_provider.dart';
import '../../providers/weight_goal_providers.dart';
import '../../services/feature_flags.dart';
import '../../utils/profile_calculations.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../debug/ui_gallery_screen.dart';
import '../fasting/fasting_screen.dart';
import 'exercise_library_screen.dart';
import 'widgets/appearance_sheets.dart';
import 'profile_screen.dart';
import 'program_list_screen.dart';
import '../flash/flash_workouts_screen.dart';
import '../tasks/daily_tasks_screen.dart';
import '../history/session_history_screen.dart';
import '../weight/weight_hub_screen.dart';

/// The Hub tab: every place and setting that is not Today or Progress, as
/// grouped [ListRow]s (profile, training, tracking, appearance, labs, data) under
/// a large title, with a short live value on the right where the app
/// already knows one.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// `recentSessionsProvider` reads at most this many sessions.
  static const _sessionCap = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final program = ref.watch(activeProgramProvider).valueOrNull;
    final week = ref.watch(currentProgramWeekProvider).valueOrNull;
    final flashCount = ref.watch(flashWorkoutsProvider).valueOrNull?.length;
    final exerciseCount = ref.watch(exercisesProvider).valueOrNull?.length;
    final sessionCount = ref.watch(recentSessionsProvider).valueOrNull?.length;
    final taskCount = ref.watch(dailyTasksProvider).valueOrNull?.length;
    // Same number as Today's bodyweight card: the latest weigh-in, or the
    // goal plan's trend weight when nothing is logged yet.
    final weightVm = ref.watch(weightGoalHomeViewModelProvider);
    final latestWeight =
        weightVm.latestWeightKg ??
        weightVm.trendWeightKg ??
        ref.watch(latestBodyweightProvider).valueOrNull?.weightKg;
    final themeState = ref.watch(themeProvider);
    final isDarkMode = themeState.brightness == Brightness.dark;
    final accent = themeState.accent;
    final background = themeState.background;
    final flags = ref.watch(featureFlagsProvider);
    final fastingOn = ref.watch(featureEnabledProvider(AppFeature.fasting));

    void push(Widget screen) => Navigator.of(context).push(glassRoute(screen));

    final sections = <Widget>[
      AppCard.rows(
        children: [
          ListRow(
            // Flies to the top right of the bar as the row scrolls away,
            // so the profile stays one tap away down the page.
            leading: MorphingAction.avatar(
              label: 'Profile',
              onPressed: () => push(const ProfileScreen()),
              child: const IconTile(icon: Icons.person_rounded, circle: true),
            ),
            title: profile?.name.isNotEmpty == true
                ? profile!.name
                : 'Set up your profile',
            subtitle: _profileSummary(profile),
            onTap: () => push(const ProfileScreen()),
          ),
        ],
      ),
      CardSection(
        label: 'Training',
        children: [
          AppCard.rows(
            children: [
              ListRow(
                icon: Icons.fitness_center_rounded,
                title: 'Programs',
                subtitle: program == null
                    ? 'No active program'
                    : (week == null
                          ? program.name
                          : '${program.name} · week $week'),
                onTap: () => push(const ProgramListScreen()),
              ),
              ListRow(
                icon: Icons.bolt_rounded,
                title: 'Flash workouts',
                value: _count(flashCount),
                onTap: () => push(const FlashWorkoutsScreen()),
              ),
              ListRow(
                icon: Icons.menu_book_rounded,
                title: 'Exercises',
                value: _count(exerciseCount),
                onTap: () => push(const ExerciseLibraryScreen()),
              ),
              ListRow(
                icon: Icons.history_rounded,
                title: 'History',
                value: _sessions(sessionCount),
                onTap: () => push(const SessionHistoryScreen()),
              ),
            ],
          ),
        ],
      ),
      CardSection(
        label: 'Tracking',
        children: [
          AppCard.rows(
            children: [
              ListRow(
                icon: Icons.monitor_weight_outlined,
                title: 'Weight',
                value: latestWeight == null
                    ? null
                    : '${latestWeight.toStringAsFixed(1)} kg',
                onTap: () => push(const WeightHubScreen()),
              ),
              ListRow(
                icon: Icons.medication_outlined,
                title: 'Supplements',
                value: _count(taskCount),
                onTap: () => push(const DailyTasksScreen()),
              ),
              if (fastingOn)
                ListRow(
                  icon: Icons.timer_outlined,
                  title: 'Fasting',
                  value: _fastingValue(ref),
                  onTap: () => push(const FastingScreen()),
                ),
            ],
          ),
        ],
      ),
      CardSection(
        label: 'Appearance',
        children: [
          AppCard.rows(
            children: [
              ListRow(
                icon: Icons.dark_mode_outlined,
                title: 'Dark mode',
                chevron: false,
                onTap: () =>
                    ref.read(themeProvider.notifier).toggleBrightness(),
                trailing: Switch(
                  value: isDarkMode,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (_) =>
                      ref.read(themeProvider.notifier).toggleBrightness(),
                ),
              ),
              ListRow(
                icon: Icons.palette_outlined,
                title: 'Colour',
                value: accent.label,
                onTap: () async {
                  final picked = await showAccentSchemeSheet(
                    context,
                    current: accent,
                  );
                  if (picked != null) {
                    await ref.read(themeProvider.notifier).setAccent(picked);
                  }
                },
              ),
              ListRow(
                icon: Icons.wallpaper_outlined,
                title: 'Background',
                value: background.label,
                onTap: () async {
                  final picked = await showBackgroundStyleSheet(
                    context,
                    current: background,
                  );
                  if (picked != null) {
                    await ref
                        .read(themeProvider.notifier)
                        .setBackground(picked);
                  }
                },
              ),
            ],
          ),
        ],
      ),
      // ── Labs: one switch per feature flag, in release builds too ──
      if (AppFeature.values.isNotEmpty)
        CardSection(
          label: 'Labs',
          children: [
            AppCard.rows(
              children: [
                for (final feature in AppFeature.values)
                  ListRow(
                    icon: Icons.science_outlined,
                    title: feature.label,
                    subtitle: feature.description,
                    chevron: false,
                    onTap: () =>
                        ref.read(featureFlagsProvider.notifier).toggle(feature),
                    trailing: Switch(
                      key: ValueKey('labs-switch-${feature.name}'),
                      value: flags[feature] ?? false,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (on) => ref
                          .read(featureFlagsProvider.notifier)
                          .setEnabled(feature, on),
                    ),
                  ),
              ],
            ),
          ],
        ),
      CardSection(
        label: 'Data',
        children: [
          AppCard.rows(
            children: [
              ListRow(
                icon: Icons.delete_outline_rounded,
                title: 'Clear all sessions & PRs',
                subtitle: 'Permanently removes workout history',
                destructive: true,
                onTap: () => _confirmClearHistory(context, ref),
              ),
            ],
          ),
        ],
      ),
      // ── Developer (debug builds only) ─────────────────────────
      if (kDebugMode)
        CardSection(
          label: 'Developer',
          children: [
            AppCard.rows(
              children: [
                ListRow(
                  icon: Icons.widgets_outlined,
                  title: 'Component gallery',
                  subtitle: 'Every UI kit component, in every state',
                  onTap: () => push(const UiGalleryScreen()),
                ),
              ],
            ),
          ],
        ),
    ];

    // The same frame as Today and Progress: a large title that scrolls
    // away, glass behind the status bar, and Hue's spacing between groups.
    return Scaffold(
      backgroundColor: context.colors.background,
      body: LargeTitleScrollView(
        title: 'Hub',
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.lg,
              AppSpace.gutter,
              MediaQuery.paddingOf(context).bottom + AppSpace.xl,
            ),
            sliver: SliverList.list(
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpace.section),
                  sections[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "BMI 23.9 · Normal weight · 1980 kcal" once age, height and weight
  /// are known; otherwise a prompt.
  static String _profileSummary(UserProfile? profile) {
    if (profile == null ||
        profile.age == null ||
        profile.heightCm == null ||
        profile.weightKg == null) {
      return 'Tap to add your details';
    }
    final calc = ProfileCalculations(
      gender: profile.gender,
      age: profile.age!,
      heightCm: profile.heightCm!,
      weightKg: profile.weightKg!,
      targetWeightKg: profile.targetWeightKg ?? profile.weightKg!,
      fitnessGoal: profile.fitnessGoal,
      activityLevel: profile.activityLevel,
      weeklyRateKg:
          profile.weeklyRateKg ??
          ProfileCalculations.recommendedRate(profile.fitnessGoal),
    );
    return 'BMI ${calc.bmi.toStringAsFixed(1)} · ${calc.bmiCategory} · '
        '${calc.dailyCalories.round()} kcal';
  }

  /// The Fasting row's value: the timed protocol ("16:8"), or the fast
  /// days a week ("2 fast days"); nothing before a schedule exists.
  static String? _fastingValue(WidgetRef ref) {
    final schedule = ref.watch(fastingScheduleModelProvider);
    if (schedule == null) return null;
    final protocol = schedule.protocol;
    if (protocol != null) return protocol.label;
    final n = schedule.fastDaysPerWeek;
    if (n == 0) return null;
    return n == 1 ? '1 fast day' : '$n fast days';
  }

  static String? _count(int? n) => (n == null || n == 0) ? null : '$n';

  static String? _sessions(int? n) {
    if (n == null || n == 0) return null;
    if (n >= _sessionCap) return '$_sessionCap+ sessions';
    return n == 1 ? '1 session' : '$n sessions';
  }

  Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Clear all sessions & PRs?',
      message:
          'This will permanently delete all logged sessions, sets, and '
          'personal records. Your program setup and exercise library are kept. '
          'This cannot be undone.',
      confirmLabel: 'Clear all history',
      destructive: true,
    );
    if (confirmed != true || !context.mounted) return;

    final db = ref.read(databaseProvider);
    await db.setsDao.clearAllSets();
    await db.sessionsDao.clearAllSessions();

    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Workout history cleared.')));
    }
  }
}
