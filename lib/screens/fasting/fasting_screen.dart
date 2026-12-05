import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/daos/fasting_dao.dart';
import '../../models/fasting.dart';
import '../../providers/fasted_training_providers.dart';
import '../../providers/fasting_actions.dart';
import '../../providers/fasting_providers.dart';
import '../../utils/fasting_calculations.dart';
import '../../widgets/ui/ui.dart';
import 'fasting_plan_basis.dart';
import 'widgets/end_fast_sheet.dart';
import 'widgets/fasted_vs_fed_tile.dart';
import 'widgets/fast_edit_sheet.dart';
import 'widgets/fasting_hero_card.dart';
import 'widgets/fasting_history_list.dart';
import 'widgets/fasting_setup_sheet.dart';
import 'widgets/fasting_stats_row.dart';
import 'widgets/fasting_week_card.dart';

/// The Fasting screen (fasting spec §6.2), pushed with `glassRoute`: the
/// hero with the live ring and the one primary button, this week, the
/// stats and the history. Before any schedule exists it shows the empty
/// state and "Set up fasting".
///
/// The feature flag is checked by the entry points (F5), not here; the
/// live state comes from [fastingNowProvider], which reads it.
class FastingScreen extends ConsumerWidget {
  const FastingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final scheduleRows = ref.watch(fastingScheduleProvider);
    final spansValue = ref.watch(fastSpansProvider);
    final logsValue = ref.watch(fastDayLogsProvider);
    final loading =
        !scheduleRows.hasValue || !spansValue.hasValue || !logsValue.hasValue;
    final schedule = ref.watch(fastingScheduleModelProvider);
    final spans = spansValue.valueOrNull ?? const <FastSpan>[];
    final hasOpenFast = spans.any((s) => s.isOpen);
    final empty = !loading && schedule == null && !hasOpenFast;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: 'Fasting',
            trailing: empty
                ? null
                : TextAction(
                    label: 'Schedule',
                    large: true,
                    onPressed: () => showFastingSetupSheet(context),
                  ),
          ),
          Expanded(
            child: loading
                ? const SizedBox.shrink()
                : MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: empty
                        ? _EmptyContent(
                            spans: spans,
                            logs: logsValue.valueOrNull ?? const [],
                          )
                        : const _FastingContent(),
                  ),
          ),
          if (empty)
            ColoredBox(
              color: c.background,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    AppSpace.sm,
                    AppSpace.gutter,
                    AppSpace.lg,
                  ),
                  child: PrimaryButton(
                    label: 'Set up fasting',
                    onPressed: () => showFastingSetupSheet(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _listPadding = EdgeInsets.fromLTRB(
  AppSpace.gutter,
  AppSpace.xs,
  AppSpace.gutter,
  AppSpace.xl,
);

/// The current time for the fasting screens, ticking once a minute.
DateTime _now(WidgetRef ref) =>
    ref.watch(fastingClockProvider).valueOrNull ?? DateTime.now();

/// No schedule yet: the empty state, then any history kept from before.
class _EmptyContent extends ConsumerWidget {
  const _EmptyContent({required this.spans, required this.logs});

  final List<FastSpan> spans;
  final List<FastDayLog> logs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = _now(ref);
    return ListView(
      padding: _listPadding,
      children: [
        const EmptyState(
          icon: Icons.timer_outlined,
          title: 'Track your fasts',
          message:
              'Timed fasts and fast days feed your calorie targets and '
              'weigh-in trend.',
        ),
        if (spans.isNotEmpty || logs.isNotEmpty) ...[
          const GroupLabel('History'),
          FastingHistoryList(
            fasts: spans,
            fastDays: logs,
            now: now,
            onFastTap: (f) => showFastEditSheet(context, f),
            onFastDayTap: (d) => showFastDayEditSheet(context, d),
          ),
        ],
      ],
    );
  }
}

class _FastingContent extends ConsumerWidget {
  const _FastingContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = _now(ref);
    final state = ref.watch(fastingNowProvider);
    final schedule = ref.watch(fastingScheduleModelProvider);
    final spans = ref.watch(fastSpansProvider).valueOrNull ?? const [];
    final logs = ref.watch(fastDayLogsProvider).valueOrNull ?? const [];
    final basis = ref.watch(fastingPlanBasisProvider);
    final actions = ref.read(fastingActionsProvider);
    final today = fastingDateOnly(now);

    // The last seven days, today last; a fast counts on the day it ended.
    final from = fastingAddDays(today, -6);
    final success = <DateTime, bool>{
      for (final start in [
        fastingWeekStartOf(from),
        fastingAddDays(fastingWeekStartOf(from), 7),
      ])
        for (final m in FastingCalculations.weekMarks(
          start,
          spans,
          logs,
          schedule,
          now,
        ))
          m.day: m.success,
    };
    final lastSeven = [
      for (var i = 0; i < 7; i++) success[fastingAddDays(from, i)] ?? false,
    ];

    // The plan week's calorie targets (spec §5.1), with a weight plan.
    final targets = basis == null || schedule == null
        ? null
        : FastingCalculations.dayTargets(
            weekStart: now,
            baseKcal: basis.baseKcal,
            schedule: schedule,
            days: logs,
            mode: schedule.calorieMode,
            goalDirection: basis.goalDirection,
            now: now,
          );
    final todayKcal = targets
        ?.where((d) => d.day == today)
        .map((d) => d.kcal)
        .firstOrNull;

    FastSpan? lastFast;
    for (final s in spans) {
      final end = s.endedAt;
      if (end == null) continue;
      if (lastFast == null || end.isAfter(lastFast.endedAt!)) lastFast = s;
    }
    final todayFastDay = FastingCalculations.resolveFastDay(
      now,
      schedule,
      logs,
    );

    Future<void> start() async {
      try {
        await actions.startFast();
      } on FastAlreadyRunningException {
        // Already running: the screen shows it as soon as the data updates.
      }
    }

    Future<void> end() async {
      final s = state;
      final span = s is FastingActive
          ? s.span
          : spans.where((f) => f.isOpen).firstOrNull;
      if (span == null) return;
      final result = await showEndFastSheet(context, span);
      if (result == EndFastResult.discarded && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Under a minute, so the fast wasn't saved."),
          ),
        );
      }
    }

    Future<void> toggleFastDay() async {
      final fd = todayFastDay;
      if (fd == null) return;
      await actions.logFastDay(
        today,
        fd.isFasting ? FastDayStatus.broken : FastDayStatus.done,
        type: fd.type,
      );
    }

    const gap = SizedBox(height: AppSpace.cardGap);
    return ListView(
      padding: _listPadding,
      children: [
        FastingHeroCard(
          state: state,
          now: now,
          lastFast: lastFast,
          defaultTargetMinutes: schedule?.defaultTargetMinutes,
          todayKcal: todayKcal,
          todayFastDay: todayFastDay,
          onStart: start,
          onEnd: end,
          onEditFast: (f) => showFastEditSheet(context, f),
          onToggleFastDay: toggleFastDay,
        ),
        gap,
        FastingWeekCard(lastSevenDays: lastSeven, now: now, targets: targets),
        gap,
        FastingStatsRow(
          streak: FastingCalculations.streak(spans, logs, schedule, now),
          stats: FastingCalculations.stats(spans, now),
          fastedVsFedTile: FastedVsFedTile(
            result: ref.watch(fastedVsFedProvider).valueOrNull,
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        const GroupLabel('History'),
        FastingHistoryList(
          fasts: spans,
          fastDays: logs,
          now: now,
          onFastTap: (f) => showFastEditSheet(context, f),
          onFastDayTap: (d) => showFastDayEditSheet(context, d),
        ),
      ],
    );
  }
}
