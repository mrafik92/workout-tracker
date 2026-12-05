import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../providers/program_providers.dart';
import '../../providers/daily_tasks_providers.dart';
import '../../providers/flash_workouts_providers.dart';
import '../../providers/theme_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../settings/profile_screen.dart';
import '../settings/program_list_screen.dart';
import 'widgets/challenges_home_section.dart';
import 'widgets/supplements_home_card.dart';
import 'widgets/flash_workout_home_card.dart';
import 'widgets/next_workout_card.dart';
import 'widgets/progressive_overload_card.dart';
import 'widgets/weekly_pr_card.dart';
import 'widgets/weight_goal_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeProgramAsync = ref.watch(activeProgramProvider);
    final tasksAsync = ref.watch(dailyTasksProvider);
    final flashWorkoutsAsync = ref.watch(flashWorkoutsProvider);

    final themeState = ref.watch(themeProvider);
    final backdrop =
        Theme.of(context).brightness == Brightness.dark &&
        themeState.background == BackgroundStyle.black;

    final screen = LargeTitleScrollView(
      meta: _todayLabel(DateTime.now()),
      title: 'Train',
      // The art scrolls away with the header; its bars end above the date.
      background: backdrop ? const AccentBackdrop() : null,
      leading: IconAction(
        icon: Icons.person_rounded,
        tooltip: 'Profile',
        onPressed: () =>
            Navigator.of(context).push(glassRoute(const ProfileScreen())),
      ),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.gutter,
            AppSpace.lg,
            AppSpace.gutter,
            MediaQuery.paddingOf(context).bottom + AppSpace.xl,
          ),
          sliver: activeProgramAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) =>
                SliverFillRemaining(child: Center(child: Text('Error: $e'))),
            data: (program) {
              final enabledTasks =
                  (tasksAsync.valueOrNull ?? const <DailyTask>[])
                      .where((t) => t.isEnabled)
                      .toList();
              final flashWorkouts =
                  flashWorkoutsAsync.valueOrNull ?? const <WodTemplate>[];
              final sections = program == null
                  ? _noProgramSections(
                      context,
                      ref,
                      enabledTasks,
                      flashWorkouts,
                    )
                  : _dashboardSections(enabledTasks, flashWorkouts);
              return SliverList.list(children: _spaced(sections));
            },
          ),
        ),
      ],
    );
    if (!backdrop) return screen;
    return Stack(
      children: [
        const Positioned.fill(child: AccentGroundTint()),
        screen,
      ],
    );
  }

  /// Sections separated by the section gap, as on Hue's home screen. A
  /// section that renders nothing (no next workout) collapses to zero
  /// height, so the gap after it is the only cost.
  static List<Widget> _spaced(List<Widget> sections) => [
    for (var i = 0; i < sections.length; i++) ...[
      if (i > 0) const SizedBox(height: AppSpace.section),
      sections[i],
    ],
  ];

  List<Widget> _noProgramSections(
    BuildContext context,
    WidgetRef ref,
    List<DailyTask> enabledTasks,
    List<WodTemplate> flashWorkouts,
  ) {
    final allPrograms =
        ref.watch(allProgramsProvider).valueOrNull ?? const <Program>[];
    final hasLibraryPrograms = allPrograms.isNotEmpty;
    final t = context.type;

    return [
      CardSection(
        label: 'Program',
        children: [
          AppCard.hero(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No active program', style: t.title),
                const SizedBox(height: 2),
                Text(
                  hasLibraryPrograms
                      ? 'You have ${allPrograms.length} saved program${allPrograms.length == 1 ? '' : 's'}. Activate one or create a new one to start training.'
                      : 'Set up a program to get guided training.',
                  style: t.meta,
                ),
                const SizedBox(height: AppSpace.lg),
                PrimaryButton(
                  label: hasLibraryPrograms
                      ? 'Choose or create program'
                      : 'Create program',
                  onPressed: () => Navigator.of(context).push(
                    glassRoute(
                      ProgramListScreen(autoPromptCreate: !hasLibraryPrograms),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      if (enabledTasks.isNotEmpty) SupplementsHomeCard(tasks: enabledTasks),
      if (flashWorkouts.isNotEmpty)
        FlashWorkoutsHomeCard(workouts: flashWorkouts),
      const ChallengesHomeSection(),
    ];
  }

  List<Widget> _dashboardSections(
    List<DailyTask> enabledTasks,
    List<WodTemplate> flashWorkouts,
  ) {
    return [
      const NextWorkoutCard(),
      const CardSection(
        label: 'This week',
        children: [
          TileRow(start: ProgressiveOverloadCard(), end: WeightGoalCard()),
          WeeklyPRCard(),
        ],
      ),
      if (enabledTasks.isNotEmpty) SupplementsHomeCard(tasks: enabledTasks),
      if (flashWorkouts.isNotEmpty)
        FlashWorkoutsHomeCard(workouts: flashWorkouts),
      const ChallengesHomeSection(),
    ];
  }
}

// ─── The date above the title ────────────────────────────────────────────────

const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Thursday, 3 December".
String _todayLabel(DateTime now) =>
    '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}';
