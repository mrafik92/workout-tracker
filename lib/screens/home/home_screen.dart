import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../providers/program_providers.dart';
import '../../providers/daily_tasks_providers.dart';
import '../../providers/flash_workouts_providers.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_route.dart';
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

    return Stack(
      children: [
        const Positioned.fill(child: GlassBackground()),
        CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.of(context).padding.top + 12,
                16,
                MediaQuery.of(context).padding.bottom + 50,
              ),
              sliver: activeProgramAsync.when(
                loading: () => const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => SliverFillRemaining(
                  child: Center(child: Text('Error: $e')),
                ),
                data: (program) {
                  final enabledTasks = (tasksAsync.valueOrNull ?? const <DailyTask>[])
                      .where((t) => t.isEnabled)
                      .toList();
                  final flashWorkouts =
                      flashWorkoutsAsync.valueOrNull ?? const <WodTemplate>[];
                  if (program == null) {
                    return _buildNoProgramState(context, ref, enabledTasks, flashWorkouts);
                  }
                  return _buildDashboard(context, ref, enabledTasks, flashWorkouts);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildFlashWorkoutsSection(List<WodTemplate> flashWorkouts) {
    if (flashWorkouts.isEmpty) return const [];
    return [
      const _SectionLabel(label: 'FLASH WORKOUTS'),
      const SizedBox(height: 12),
      ...flashWorkouts.expand((w) => [
            FlashWorkoutHomeCard(wod: w),
            const SizedBox(height: 8),
          ]),
    ];
  }

  Widget _buildNoProgramState(BuildContext context, WidgetRef ref,
      List<DailyTask> enabledTasks, List<WodTemplate> flashWorkouts) {
    final allPrograms =
        ref.watch(allProgramsProvider).valueOrNull ?? const <Program>[];
    final hasLibraryPrograms = allPrograms.isNotEmpty;

    return SliverList(
      delegate: SliverChildListDelegate([
        const _TodayHeader(),
        GlassCard(
          borderRadius: 32,
          child: Column(
            children: [
              Icon(
                Icons.fitness_center,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'No Active Program',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                hasLibraryPrograms
                    ? 'You have ${allPrograms.length} saved program${allPrograms.length == 1 ? '' : 's'}. Activate one or create a new program to start training.'
                    : 'Set up a workout program to get started with guided training.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  glassRoute(
                    ProgramListScreen(autoPromptCreate: !hasLibraryPrograms),
                  ),
                ),
                icon: Icon(hasLibraryPrograms
                    ? Icons.playlist_play_rounded
                    : Icons.add),
                label: Text(hasLibraryPrograms
                    ? 'Choose or Create Program'
                    : 'Create Program'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const ChallengesHomeSection(),
        if (flashWorkouts.isNotEmpty) ...[
          const SizedBox(height: 26),
          ..._buildFlashWorkoutsSection(flashWorkouts),
        ],
        if (enabledTasks.isNotEmpty) ...[
          const SizedBox(height: 26),
          SupplementsHomeCard(tasks: enabledTasks),
        ],
        const SizedBox(height: 16),
      ]),
    );
  }

  Widget _buildDashboard(BuildContext context, WidgetRef ref,
      List<DailyTask> enabledTasks, List<WodTemplate> flashWorkouts) {
    return SliverList(
      delegate: SliverChildListDelegate([
        const _TodayHeader(),
        // ── Hero card ────────────────────────────────────────────────────
        const _SectionLabel(label: 'TRAIN'),
        const SizedBox(height: 12),
        const NextWorkoutCard(),
        const SizedBox(height: 24),
        const ProgressiveOverloadCard(),
        const SizedBox(height: 24),
        const WeightGoalCard(),
        const SizedBox(height: 12),
        const WeeklyPRCard(),
        const SizedBox(height: 28),

        // ── Challenges ───────────────────────────────────────────────────
        const ChallengesHomeSection(),

        // ── Flash workouts ───────────────────────────────────────────────
        if (flashWorkouts.isNotEmpty) ...[
          const SizedBox(height: 28),
          ..._buildFlashWorkoutsSection(flashWorkouts),
        ],

        // ── Supplements ──────────────────────────────────────────────────
        if (enabledTasks.isNotEmpty) ...[
          const SizedBox(height: 28),
          SupplementsHomeCard(tasks: enabledTasks),
        ],
        const SizedBox(height: 24),
      ]),
    );
  }
}

// ─── Screen header: date, title and a shortcut to the profile ────────────────

class _TodayHeader extends StatelessWidget {
  const _TodayHeader();

  static const _days = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
    'Sunday',
  ];
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final date =
        '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}';
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.1,
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: cs.surfaceContainerHighest,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context)
                  .push(glassRoute(const ProfileScreen())),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.person_rounded,
                  size: 22,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section label ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Colors.transparent,
          ),
        ),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: Colors.white54,
            ),
          ),
        ],
      ),
    );
  }
}
