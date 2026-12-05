import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../models/personal_record_entry.dart';
import '../../models/weight_history_point.dart';
import '../../providers/database_provider.dart';
import '../../providers/exercise_providers.dart';
import '../../providers/session_providers.dart';
import '../../widgets/exercise_media.dart';
import '../../widgets/ui/ui.dart';
import 'widgets/history_trend_chart.dart';
import 'widgets/lift_goal_sheet.dart';
import 'widgets/records_format.dart';
import 'widgets/rep_max_list.dart';

/// What the trend card of [ExerciseHistoryScreen] plots.
enum _Metric { topSet, oneRm, volume }

class ExerciseHistoryScreen extends ConsumerStatefulWidget {
  final PersonalRecordEntry record;
  const ExerciseHistoryScreen({super.key, required this.record});

  @override
  ConsumerState<ExerciseHistoryScreen> createState() =>
      _ExerciseHistoryScreenState();
}

class _ExerciseHistoryScreenState extends ConsumerState<ExerciseHistoryScreen> {
  // Chronological order (oldest → newest) — used for the chart
  List<WeightHistoryPoint> _history = [];
  List<WorkoutSet> _allSets = [];

  /// Session dates by id, to place the per-session 1RM and volume.
  Map<int, DateTime> _sessionDates = const {};
  double? _goalKg;
  int _goalReps = 5;
  bool _loading = true;
  _Metric _metric = _Metric.topSet;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final points = await db.setsDao.getWeightHistoryForExercise(
      widget.record.exerciseId,
    );
    final sets = await db.setsDao.getSetsForExercise(widget.record.exerciseId);
    final goals = await ref.read(exerciseGoalsProvider.future);
    final goal = goals[widget.record.exerciseId];
    var sessionDates = const <int, DateTime>{};
    try {
      final sessions = await ref.read(sessionHistoryProvider.future);
      sessionDates = {for (final s in sessions) s.session.id: s.session.date};
    } catch (_) {
      // The 1RM and volume views stay empty; the top-set view still works.
    }

    if (!mounted) return;
    setState(() {
      _history = points; // already ASC by date from the query
      _allSets = sets;
      _sessionDates = sessionDates;
      _goalKg = goal?.targetWeightKg;
      _goalReps = goal?.targetReps ?? 5;
      _loading = false;
    });
  }

  Future<void> _showGoalDialog() async {
    final pr = widget.record;
    final result = await showLiftGoalSheet(
      context,
      exerciseName: pr.exerciseName,
      currentPr: pr.maxWeightKg > 0
          ? 'PR ${fmtKg(pr.maxWeightKg)} kg · '
                'Est. 1RM ~${fmtKg(pr.estimatedOneRm)} kg'
          : null,
      initialWeight: _goalKg != null ? fmtKg(_goalKg!) : '',
      initialReps: '$_goalReps',
      canRemove: _goalKg != null,
    );
    if (result == null) return;

    if (result.action == LiftGoalAction.remove) {
      await removeExerciseLiftGoal(widget.record.exerciseId);
      ref.invalidate(exerciseGoalsProvider);
      if (mounted) setState(() => _goalKg = null);
    } else {
      final v = double.tryParse(result.weightText.replaceAll(',', '.'));
      final r = (int.tryParse(result.repsText.trim()) ?? 5).clamp(1, 50);
      if (v != null && v > 0) {
        await saveExerciseLiftGoal(
          exerciseId: widget.record.exerciseId,
          targetWeightKg: v,
          targetReps: r,
        );
        ref.invalidate(exerciseGoalsProvider);
        if (mounted) {
          setState(() {
            _goalKg = v;
            _goalReps = r;
          });
        }
      }
    }
  }

  /// Per-session values from the logged sets, oldest first.
  List<TrendPoint> _fromSets(double Function(List<WorkoutSet> sets) reduce) {
    final bySession = <int, List<WorkoutSet>>{};
    for (final s in _allSets) {
      (bySession[s.sessionId] ??= []).add(s);
    }
    final points = <TrendPoint>[
      for (final e in bySession.entries)
        if (_sessionDates[e.key] != null)
          TrendPoint(_sessionDates[e.key]!, reduce(e.value)),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return points;
  }

  List<TrendPoint> _series(_Metric metric) => switch (metric) {
    _Metric.topSet => [
      for (final h in _history) TrendPoint(h.date, h.maxWeightKg),
    ],
    _Metric.oneRm => _fromSets(
      (sets) => sets
          .map((s) => s.weightKg * (1 + s.reps / 30.0))
          .reduce((a, b) => a > b ? a : b),
    ),
    _Metric.volume => _fromSets(
      (sets) => sets.fold(0.0, (sum, s) => sum + s.weightKg * s.reps),
    ),
  };

  String _fmtMetric(_Metric metric, double v) => switch (metric) {
    _Metric.volume => fmtThousands(v),
    _Metric.oneRm => fmtKg((v * 2).round() / 2.0),
    _Metric.topSet => fmtKg(v),
  };

  @override
  Widget build(BuildContext context) {
    final pr = widget.record;
    final category = pr.exerciseCategory.trim();
    final exercise = ref.watch(exerciseProvider(pr.exerciseId)).value;

    return Scaffold(
      body: Column(
        children: [
          ScreenHeader.pushed(
            title: pr.exerciseName,
            meta: category.isEmpty ? null : category,
            trailing: pr.isWeightedReps
                ? TextAction(
                    label: _goalKg != null ? 'Edit goal' : 'Set goal',
                    large: true,
                    onPressed: _showGoalDialog,
                  )
                : null,
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        0,
                        AppSpace.gutter,
                        MediaQuery.of(context).padding.bottom + AppSpace.xl,
                      ),
                      children: [
                        if (exercise != null && exerciseHasMedia(exercise)) ...[
                          _figureCard(exercise),
                          const SizedBox(height: AppSpace.cardGap),
                        ],
                        _trendCard(context),
                        const SizedBox(height: AppSpace.cardGap),
                        _recordsCard(context),
                        if (pr.isWeightedReps && pr.estimatedOneRm > 0) ...[
                          const SizedBox(height: AppSpace.md),
                          GroupLabel(
                            'Rep maxes',
                            trailing: Text(
                              'Estimated',
                              style: context.type.meta,
                            ),
                          ),
                          RepMaxList(
                            estimatedOneRm: pr.estimatedOneRm,
                            sets: _allSets,
                          ),
                        ],
                        if (_history.isNotEmpty) ...[
                          const SizedBox(height: AppSpace.md),
                          const GroupLabel('Sessions'),
                          _sessionsCard(context),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// How the lift moves: its figure or attached picture, looping. Tap for
  /// the full-width sheet.
  Widget _figureCard(Exercise exercise) {
    return AppCard(
      onTap: () => showExerciseMediaSheet(context, exercise),
      child: Center(
        child: ExerciseMedia(exercise: exercise, size: figureCardSize),
      ),
    );
  }

  /// Side of the figure on the history screen.
  static const double figureCardSize = 200;

  Widget _trendCard(BuildContext context) {
    final t = context.type;
    if (_history.isEmpty) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.show_chart_rounded,
          title: 'No weight history yet',
          message: 'Sessions with a logged weight show up here.',
        ),
      );
    }

    final showMetrics = widget.record.isWeightedReps;
    final metric = showMetrics ? _metric : _Metric.topSet;
    final series = _series(metric);
    final latest = series.isEmpty ? null : series.last.value;
    final change = series.length < 2
        ? null
        : series.last.value - series.first.value;
    final caption = switch (metric) {
      _Metric.topSet => 'Heaviest set',
      _Metric.oneRm => 'Best estimated 1RM',
      _Metric.volume => 'Volume',
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          if (showMetrics)
            Segmented<_Metric>(
              options: const [
                SegmentOption(_Metric.topSet, 'Top set'),
                SegmentOption(_Metric.oneRm, 'Est. 1RM'),
                SegmentOption(_Metric.volume, 'Volume'),
              ],
              selected: _metric,
              onChanged: (m) => setState(() => _metric = m),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  value: latest == null ? '–' : _fmtMetric(metric, latest),
                  unit: 'kg',
                  caption:
                      '$caption · last of ${series.length} '
                      '${series.length == 1 ? 'session' : 'sessions'}',
                ),
              ),
              if (change != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Delta.of(
                    metric == _Metric.volume ? change.roundToDouble() : change,
                    suffix: ' kg',
                  ),
                ),
            ],
          ),
          if (series.length >= 2)
            HistoryTrendChart(
              points: series,
              format: (v) => '${_fmtMetric(metric, v)} kg',
            )
          else
            Text('Log another session to see a trend.', style: t.meta),
        ],
      ),
    );
  }

  Widget _recordsCard(BuildContext context) {
    final pr = widget.record;
    final List<Widget> stats;
    if (pr.isTimed) {
      stats = [
        StatBlock(
          label: 'PR',
          value: fmtSeconds(pr.maxDurationSeconds ?? 0),
          small: true,
        ),
      ];
    } else if (pr.isBodyweightReps) {
      stats = [
        StatBlock(
          label: 'Rep PR',
          value: '${pr.maxReps ?? 0}',
          unit: 'reps',
          small: true,
        ),
      ];
    } else {
      stats = [
        StatBlock(
          label: 'PR',
          value: fmtKg(pr.maxWeightKg),
          unit: 'kg',
          small: true,
        ),
        StatBlock(
          label: 'Est. 1RM',
          value: '~${fmtKg(pr.estimatedOneRm)}',
          unit: 'kg',
          small: true,
        ),
        if (_goalKg != null)
          StatBlock(
            label: 'Goal · $_goalReps reps',
            value: fmtKg(_goalKg!),
            unit: 'kg',
            small: true,
          ),
      ];
    }
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final s in stats) Expanded(child: s)],
      ),
    );
  }

  Widget _sessionsCard(BuildContext context) {
    final t = context.type;
    final pr = widget.record;
    // Most recent first.
    return AppCard.rows(
      children: [
        for (final point in _history.reversed)
          ListRow(
            title: '${fmtWeekdayDate(point.date)} ${point.date.year}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpace.sm,
              children: [
                if (point.maxWeightKg >= pr.maxWeightKg) const StatusBadge.pr(),
                Text('${fmtKg(point.maxWeightKg)} kg', style: t.body),
              ],
            ),
          ),
      ],
    );
  }
}
