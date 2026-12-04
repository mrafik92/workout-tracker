import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/weight_goal_plan.dart';
import '../../providers/home_providers.dart';
import '../../providers/user_profile_provider.dart';
import '../../providers/weight_goal_providers.dart';
import '../../utils/weight_goal_calculations.dart';
import '../../widgets/body_measure_sheets.dart';
import '../../widgets/ui/ui.dart';
import 'widgets/weight_wheel.dart';

/// Goal-setup screen (FR-004 — FR-013): choose direction, weights, target
/// date/duration and cadence, with a live pace/calorie/macro readout that
/// updates on every input change, plus caution/danger pace guardrails.
class WeightGoalSetupScreen extends ConsumerStatefulWidget {
  const WeightGoalSetupScreen({super.key});

  @override
  ConsumerState<WeightGoalSetupScreen> createState() =>
      _WeightGoalSetupScreenState();
}

class _WeightGoalSetupScreenState extends ConsumerState<WeightGoalSetupScreen> {
  String _goalDirection = 'lose';
  double _currentWeightKg = 70;
  double _desiredWeightKg = 65;
  DateTime _targetDate = DateTime.now().add(const Duration(days: 56));
  int _cadenceDays = 7;
  bool _remindersEnabled = true;

  /// Age and height drive the calorie target, and a plan is not shown
  /// without them (#19). Asked for here when the profile lacks either.
  int? _age;
  double? _heightCm;
  bool _askAboutYou = false;

  bool _initialized = false;
  bool _saving = false;

  late final TextEditingController _customCadenceCtrl;

  @override
  void initState() {
    super.initState();
    _customCadenceCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _customCadenceCtrl.dispose();
    super.dispose();
  }

  void _initFromProfile() {
    if (_initialized) return;
    final profile = ref.read(userProfileProvider).valueOrNull;
    final latest = ref.read(latestBodyweightProvider).valueOrNull;
    // A goal saved without age or height has no plan yet; edit it like one
    // instead of starting over (#19).
    final plan =
        ref.read(weightGoalPlanProvider) ??
        (WeightGoalPlan.isMissingAboutYou(profile)
            ? WeightGoalPlan.fromProfile(
                profile!.copyWith(
                  age: Value(profile.age ?? 30),
                  heightCm: Value(profile.heightCm ?? 170),
                ),
              )
            : null);
    _age = profile?.age;
    _heightCm = profile?.heightCm;
    _askAboutYou = _age == null || _heightCm == null;

    if (plan != null) {
      // Editing an existing plan.
      _goalDirection = plan.goalDirection;
      _currentWeightKg = latest?.weightKg ?? plan.startWeightKg;
      _desiredWeightKg = plan.targetWeightKg;
      _targetDate = plan.targetDate;
      _cadenceDays = plan.weighInIntervalDays;
      _remindersEnabled = plan.remindersEnabled;
    } else {
      final rawGoal = profile?.fitnessGoal;
      _goalDirection =
          (rawGoal == 'lose' || rawGoal == 'build' || rawGoal == 'maintain')
          ? rawGoal!
          : 'maintain';
      _currentWeightKg = latest?.weightKg ?? profile?.weightKg ?? 70;
      _desiredWeightKg = profile?.targetWeightKg ?? _currentWeightKg;
    }
    _customCadenceCtrl.text = '$_cadenceDays';
    _initialized = true;
  }

  double get _durationWeeks {
    final days = _targetDate.difference(DateTime.now()).inHours / 24.0;
    return (days / 7.0).clamp(1 / 7, double.infinity);
  }

  bool get _missingAboutYou => _age == null || _heightCm == null;

  bool get _isMaintenance =>
      _goalDirection == 'maintain' ||
      (_desiredWeightKg - _currentWeightKg).abs() < 0.05;

  double get _requiredWeeklyRateKg {
    if (_isMaintenance) return 0;
    return (_desiredWeightKg - _currentWeightKg).abs() / _durationWeeks;
  }

  String? get _paceWarning {
    if (_isMaintenance) return null;
    return WeightGoalCalculations.paceWarningFor(
      _goalDirection,
      _requiredWeeklyRateKg,
    );
  }

  WeightGoalPlanPreview get _preview {
    final profile = ref.read(userProfileProvider).valueOrNull;
    final plan = _buildPreviewPlan(profile);
    final macros = WeightGoalCalculations.macrosFor(
      plan,
      weightKgForCalc: _currentWeightKg,
    );
    return WeightGoalPlanPreview(plan: plan, macros: macros);
  }

  WeightGoalPlan _buildPreviewPlan(dynamic profile) {
    return WeightGoalPlan(
      goalDirection: _isMaintenance ? 'maintain' : _goalDirection,
      startDate: DateTime.now(),
      startWeightKg: _currentWeightKg,
      targetWeightKg: _desiredWeightKg,
      targetDate: _targetDate,
      weighInIntervalDays: _cadenceDays,
      remindersEnabled: _remindersEnabled,
      gender: profile?.gender ?? 'male',
      age: _age ?? 30,
      heightCm: _heightCm ?? 170,
      activityLevel: profile?.activityLevel ?? 'moderate',
    );
  }

  /// True until [value] has produced its first value (or failed).
  static bool _stillLoading(AsyncValue<Object?> value) =>
      !value.hasValue && !value.hasError;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The form is seeded once from the profile and the latest weigh-in.
    // Wait for both: seeding from a value that has not loaded yet falls
    // back to the plan's start weight, and saving then restarts the goal
    // from the wrong weight (#18).
    final profileLoading = _stillLoading(ref.watch(userProfileProvider));
    final latestLoading = _stillLoading(ref.watch(latestBodyweightProvider));
    if (!_initialized && (profileLoading || latestLoading)) {
      return Scaffold(
        backgroundColor: c.background,
        body: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHeader.pushed(title: 'Set weight goal'),
            Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      );
    }
    _initFromProfile();
    final preview = _preview;
    final warning = _paceWarning;
    const gap = SizedBox(height: AppSpace.cardGap);

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader.pushed(title: 'Set weight goal'),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.xs,
                  AppSpace.gutter,
                  AppSpace.xl,
                ),
                children: [
                  if (_askAboutYou) ...[_aboutYouCard(), gap],
                  _goalCard(),
                  gap,
                  _weightsCard(),
                  gap,
                  _targetDateCard(),
                  gap,
                  _cadenceCard(),
                  gap,
                  _readoutCard(preview, warning),
                  if (warning != null) ...[gap, _warningCard(warning)],
                ],
              ),
            ),
          ),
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
                  label: _saving ? 'Saving…' : 'Save goal',
                  onPressed: _saving || _missingAboutYou
                      ? null
                      : () => _onSavePressed(warning),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _aboutYouCard() {
    Widget field(String label, String value, String unit, VoidCallback onTap) =>
        Expanded(
          child: LabeledField(
            label: label,
            child: ValueField(
              value: value,
              unit: unit,
              semanticLabel: label,
              onTap: onTap,
            ),
          ),
        );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'About you'),
          Text(
            'Your age and height set your calorie target.',
            style: context.type.meta,
          ),
          Row(
            spacing: AppSpace.md,
            children: [
              field('Age', _age?.toString() ?? '', 'yrs', () async {
                final picked = await showAgeWheelSheet(
                  context,
                  initialAge: _age,
                );
                if (picked != null && mounted) setState(() => _age = picked);
              }),
              field(
                'Height',
                _heightCm?.toStringAsFixed(0) ?? '',
                'cm',
                () async {
                  final picked = await showHeightWheelSheet(
                    context,
                    initialCm: _heightCm,
                  );
                  if (picked != null && mounted) {
                    setState(() => _heightCm = picked);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _goalCard() {
    const options = [
      ('lose', 'Lose weight'),
      ('build', 'Build muscle'),
      ('maintain', 'Maintain'),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Goal'),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (key, label) in options)
                Choice(
                  label: label,
                  selected: _goalDirection == key,
                  onSelected: (_) => setState(() => _goalDirection = key),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weightsCard() {
    Widget field(String label, double kg, void Function(double) onPicked) =>
        Expanded(
          child: LabeledField(
            label: label,
            child: ValueField(
              value: kg.toStringAsFixed(1),
              unit: 'kg',
              semanticLabel: label,
              onTap: () async {
                final picked = await showWeightWheelSheet(
                  context,
                  title: label,
                  initialKg: kg,
                );
                if (picked != null && mounted) setState(() => onPicked(picked));
              },
            ),
          ),
        );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Weights'),
          Row(
            spacing: AppSpace.md,
            children: [
              field(
                'Current weight',
                _currentWeightKg,
                (v) => _currentWeightKg = v,
              ),
              field(
                'Desired weight',
                _desiredWeightKg,
                (v) => _desiredWeightKg = v,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _targetDateCard() {
    const presets = [8, 12, 16, 24];
    // The preset that matches the target date, or -1 for a picked date.
    final matched = presets.firstWhere(
      (weeks) =>
          DateTime.now()
              .add(Duration(days: weeks * 7))
              .difference(_targetDate)
              .inDays
              .abs() <
          2,
      orElse: () => -1,
    );
    final weeksAway = (_targetDate.difference(DateTime.now()).inHours / 168)
        .ceil();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          CardHeader(
            label: 'Target date',
            value: weeksAway > 0
                ? '$weeksAway ${weeksAway == 1 ? 'week' : 'weeks'} away'
                : null,
          ),
          Segmented<int>(
            options: [
              for (final weeks in presets) SegmentOption(weeks, '$weeks wks'),
            ],
            selected: matched,
            onChanged: (weeks) => setState(
              () => _targetDate = DateTime.now().add(Duration(days: weeks * 7)),
            ),
          ),
          ValueField(
            value: DateFormat('d MMM y').format(_targetDate),
            semanticLabel: 'Target date',
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _targetDate,
                firstDate: DateTime.now().add(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
              );
              if (picked != null) setState(() => _targetDate = picked);
            },
          ),
        ],
      ),
    );
  }

  Widget _cadenceCard() {
    const options = [(3, 'Every 3 days'), (7, 'Weekly'), (14, 'Every 2 weeks')];
    final custom = ![3, 7, 14].contains(_cadenceDays);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Weigh-in cadence'),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (days, label) in options)
                Choice(
                  label: label,
                  selected: _cadenceDays == days,
                  onSelected: (_) => setState(() => _cadenceDays = days),
                ),
              Choice(
                label: 'Custom',
                selected: custom,
                onSelected: (_) => setState(() {
                  _cadenceDays = 10;
                  // Show the value that will be saved, not the last preset.
                  _customCadenceCtrl.text = '$_cadenceDays';
                }),
              ),
            ],
          ),
          if (custom)
            LabeledField(
              label: 'Days between weigh-ins',
              child: TextField(
                controller: _customCadenceCtrl,
                keyboardType: TextInputType.number,
                style: context.type.body,
                onChanged: (v) {
                  final parsed = int.tryParse(v);
                  if (parsed != null && parsed > 0) {
                    setState(() => _cadenceDays = parsed);
                  }
                },
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text('Weigh-in reminders', style: context.type.body),
              ),
              Switch(
                value: _remindersEnabled,
                onChanged: (v) => setState(() => _remindersEnabled = v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _readoutCard(WeightGoalPlanPreview preview, String? warning) {
    final c = context.colors;
    final maintain = preview.plan.goalDirection == 'maintain';
    final paceColor = switch (warning) {
      'danger' => c.danger,
      'warn' => c.gold,
      _ => c.success,
    };
    Widget macro(String label, double grams) => Expanded(
      child: StatBlock(
        small: true,
        label: label,
        value: grams.round().toString(),
        unit: 'g/day',
      ),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Your plan'),
          StatBlock(
            label: 'Daily calories',
            value: preview.macros.dailyCalories.round().toString(),
            unit: 'kcal',
            caption: maintain
                ? 'Maintenance'
                : '${preview.plan.requiredWeeklyRateKg.toStringAsFixed(2)} kg/week required',
            captionColor: maintain ? null : paceColor,
          ),
          const Divider(),
          Row(
            children: [
              macro('Protein', preview.macros.proteinG),
              macro('Carbs', preview.macros.carbsG),
              macro('Fat', preview.macros.fatG),
            ],
          ),
        ],
      ),
    );
  }

  Widget _warningCard(String level) {
    final t = context.type;
    final isDanger = level == 'danger';
    final color = isDanger ? context.colors.danger : context.colors.gold;
    final recommended = _recommendedRateFor(_goalDirection);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.xs,
        children: [
          Text(
            isDanger ? 'Not recommended' : 'Heads up',
            style: t.headline.copyWith(color: color),
          ),
          Text(
            isDanger
                ? 'This pace is not recommended for safe, sustainable progress.'
                : 'This pace may be aggressive.',
            style: t.body,
          ),
          const SizedBox(height: AppSpace.sm),
          Row(
            spacing: AppSpace.md,
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Use recommended pace',
                  onPressed: () => _useRecommendedPace(recommended),
                ),
              ),
              if (isDanger)
                TextAction(
                  label: 'Save anyway',
                  color: color,
                  onPressed: () => _onSavePressed(level),
                ),
            ],
          ),
        ],
      ),
    );
  }

  double _recommendedRateFor(String goal) {
    switch (goal) {
      case 'lose':
        return 0.5;
      case 'build':
        return 0.25;
      default:
        return 0;
    }
  }

  void _useRecommendedPace(double recommendedRate) {
    if (recommendedRate <= 0) return;
    final distance = (_desiredWeightKg - _currentWeightKg).abs();
    final weeks = (distance / recommendedRate).ceil();
    setState(() {
      _targetDate = DateTime.now().add(Duration(days: weeks * 7));
    });
  }

  Future<void> _onSavePressed(String? warning) async {
    if (!_targetDate.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Target date must be in the future.')),
      );
      return;
    }
    if (warning == 'danger') {
      final confirmed = await _confirmSaveAnyway();
      if (confirmed != true) return;
    }
    await _save();
  }

  Future<bool?> _confirmSaveAnyway() {
    return showAppConfirm(
      context,
      title: 'Save this pace anyway?',
      message:
          'This pace is faster than recommended. You can still save it, '
          'but consider extending your timeframe or using the recommended '
          'pace instead.',
      confirmLabel: 'Save anyway',
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref
        .read(weightGoalActionsProvider)
        .savePlan(
          goalDirection: _isMaintenance ? 'maintain' : _goalDirection,
          startDate: DateTime.now(),
          startWeightKg: _currentWeightKg,
          targetWeightKg: _desiredWeightKg,
          targetDate: _targetDate,
          weighInIntervalDays: _cadenceDays,
          remindersEnabled: _remindersEnabled,
          age: _age,
          heightCm: _heightCm,
        );
    if (mounted) Navigator.of(context).pop();
  }
}

/// Live-readout bundle for the setup screen's preview card.
class WeightGoalPlanPreview {
  final WeightGoalPlan plan;
  final MacroTargets macros;
  const WeightGoalPlanPreview({required this.plan, required this.macros});
}
