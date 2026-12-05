import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../database/daos/fasting_dao.dart';
import '../../models/fasting.dart';
import '../../providers/fasting_actions.dart';
import '../../providers/fasting_providers.dart';
import '../../providers/program_providers.dart';
import '../../providers/daily_tasks_providers.dart';
import '../../providers/flash_workouts_providers.dart';
import '../../providers/theme_provider.dart';
import '../../providers/weight_goal_providers.dart';
import '../../services/feature_flags.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_route.dart';
import '../../utils/fasting_calculations.dart';
import '../../widgets/ui/ui.dart';
import '../fasting/fasting_screen.dart';
import '../fasting/widgets/end_fast_sheet.dart';
import '../settings/profile_screen.dart';
import '../settings/program_list_screen.dart';
import 'widgets/challenges_home_section.dart';
import 'widgets/supplements_home_card.dart';
import 'widgets/fasting_card.dart';
import 'widgets/flash_workout_home_card.dart';
import 'widgets/next_workout_card.dart';
import 'widgets/this_week_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeProgramAsync = ref.watch(activeProgramProvider);
    final tasksAsync = ref.watch(dailyTasksProvider);
    final flashWorkoutsAsync = ref.watch(flashWorkoutsProvider);
    final fasting = _fastingSlot(ref);

    final themeState = ref.watch(themeProvider);
    final backdrop =
        Theme.of(context).brightness == Brightness.dark &&
        themeState.background == BackgroundStyle.black;

    final screen = LargeTitleScrollView(
      title: 'Today',
      // The art scrolls away with the header.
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
                      fasting,
                    )
                  : _dashboardSections(enabledTasks, flashWorkouts, fasting);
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

  /// Where Today's fasting card goes (spec §6.1): nowhere with the flag off
  /// or no schedule; first while a timed fast runs; else after "This week"
  /// (after the program card without a program). Only the slot is watched
  /// here, so the minute clock rebuilds the card, not the whole screen.
  static _FastingSlot _fastingSlot(WidgetRef ref) {
    if (!ref.watch(featureEnabledProvider(AppFeature.fasting))) {
      return _FastingSlot.none;
    }
    if (ref.watch(fastingScheduleModelProvider) == null) {
      return _FastingSlot.none;
    }
    return ref.watch(
      fastingNowProvider.select(
        (s) => switch (s) {
          FastingOff() => _FastingSlot.none,
          FastingActive() => _FastingSlot.first,
          _ => _FastingSlot.afterWeek,
        },
      ),
    );
  }

  List<Widget> _noProgramSections(
    BuildContext context,
    WidgetRef ref,
    List<DailyTask> enabledTasks,
    List<WodTemplate> flashWorkouts,
    _FastingSlot fasting,
  ) {
    final allPrograms =
        ref.watch(allProgramsProvider).valueOrNull ?? const <Program>[];
    final hasLibraryPrograms = allPrograms.isNotEmpty;
    final t = context.type;

    return [
      if (fasting == _FastingSlot.first) const _TodayFastingSection(),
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
      if (fasting == _FastingSlot.afterWeek) const _TodayFastingSection(),
      if (enabledTasks.isNotEmpty) SupplementsHomeCard(tasks: enabledTasks),
      FlashWorkoutsHomeCard(workouts: flashWorkouts),
      const ChallengesHomeSection(),
    ];
  }

  List<Widget> _dashboardSections(
    List<DailyTask> enabledTasks,
    List<WodTemplate> flashWorkouts,
    _FastingSlot fasting,
  ) {
    return [
      if (fasting == _FastingSlot.first) const _TodayFastingSection(),
      const NextWorkoutCard(),
      const CardSection(label: 'This week', children: [ThisWeekCard()]),
      if (fasting == _FastingSlot.afterWeek) const _TodayFastingSection(),
      if (enabledTasks.isNotEmpty) SupplementsHomeCard(tasks: enabledTasks),
      FlashWorkoutsHomeCard(workouts: flashWorkouts),
      const ChallengesHomeSection(),
    ];
  }
}

enum _FastingSlot { none, first, afterWeek }

/// Today's fasting card with its data and actions (spec §6.1). Shown only
/// where [HomeScreen] puts it, which already checked the flag and the
/// schedule.
class _TodayFastingSection extends ConsumerWidget {
  const _TodayFastingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fastingNowProvider);
    final schedule = ref.watch(fastingScheduleModelProvider);
    final spans = ref.watch(fastSpansProvider).valueOrNull ?? const [];
    final logs = ref.watch(fastDayLogsProvider).valueOrNull ?? const [];
    final now = ref.watch(fastingClockProvider).valueOrNull ?? DateTime.now();
    final weight = ref.watch(weightGoalHomeViewModelProvider);
    final actions = ref.read(fastingActionsProvider);

    Future<void> start() async {
      try {
        await actions.startFast();
      } on FastAlreadyRunningException {
        // Already running: the card shows it as soon as the data updates.
      }
      // The clock ticks on minute boundaries, so its last value is before
      // the new fast's start, which would hide it until the next tick.
      if (context.mounted) ref.invalidate(fastingClockProvider);
    }

    Future<void> end() async {
      final s = state;
      if (s is! FastingActive) return;
      final result = await showEndFastSheet(context, s.span);
      if (result == EndFastResult.discarded && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Under a minute, so the fast wasn't saved."),
          ),
        );
      }
    }

    Future<void> toggleFastDay() async {
      final s = state;
      if (s is! FastingFastDay) return;
      await actions.logFastDay(
        fastingDateOnly(now),
        s.log?.status == FastDayStatus.done
            ? FastDayStatus.broken
            : FastDayStatus.done,
        type: s.type,
      );
    }

    return FastingCard(
      state: state,
      now: now,
      streak: FastingCalculations.streak(spans, logs, schedule, now),
      todayKcal: weight.hasPlan
          ? (weight.todayTarget?.kcal ?? weight.todayCalories)
          : null,
      todayFastDay: FastingCalculations.resolveFastDay(now, schedule, logs),
      onOpen: () =>
          Navigator.of(context).push(glassRoute(const FastingScreen())),
      onStart: start,
      onEnd: end,
      onToggleFastDay: toggleFastDay,
    );
  }
}
