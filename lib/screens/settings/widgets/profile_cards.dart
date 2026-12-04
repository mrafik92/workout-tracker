import 'package:flutter/material.dart';

import '../../../utils/profile_calculations.dart';
import '../../../widgets/ui/ui.dart';

// ── About you ─────────────────────────────────────────────────────────────────

/// Name, gender and the four body measurements. Each measurement is a
/// [ValueField] that opens its picker.
class ProfileAboutCard extends StatelessWidget {
  const ProfileAboutCard({
    super.key,
    required this.nameController,
    required this.gender,
    required this.onGenderChanged,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
    required this.onAgeTap,
    required this.onHeightTap,
    required this.onWeightTap,
    required this.onTargetTap,
  });

  final TextEditingController nameController;
  final String gender;
  final ValueChanged<String> onGenderChanged;
  final int? age;
  final double? heightCm;
  final double? weightKg;
  final double? targetWeightKg;
  final VoidCallback onAgeTap;
  final VoidCallback onHeightTap;
  final VoidCallback onWeightTap;
  final VoidCallback onTargetTap;

  @override
  Widget build(BuildContext context) {
    Widget measure(
      String label,
      String? value,
      String unit,
      VoidCallback onTap,
    ) => Expanded(
      child: _Labelled(
        label: label,
        child: ValueField(
          value: value ?? '',
          unit: unit,
          placeholder: 'Tap to set',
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
          TextField(
            controller: nameController,
            textCapitalization: TextCapitalization.words,
            style: context.type.body,
            decoration: const InputDecoration(hintText: 'Your name'),
          ),
          _Labelled(
            label: 'Gender',
            child: Segmented<String>(
              options: const [
                SegmentOption('male', 'Male'),
                SegmentOption('female', 'Female'),
              ],
              selected: gender,
              onChanged: onGenderChanged,
            ),
          ),
          Row(
            spacing: AppSpace.md,
            children: [
              measure('Age', age?.toString(), 'yrs', onAgeTap),
              measure(
                'Height',
                heightCm?.toStringAsFixed(0),
                'cm',
                onHeightTap,
              ),
            ],
          ),
          Row(
            spacing: AppSpace.md,
            children: [
              measure(
                'Current weight',
                weightKg?.toStringAsFixed(1),
                'kg',
                onWeightTap,
              ),
              measure(
                'Target weight',
                targetWeightKg?.toStringAsFixed(1),
                'kg',
                onTargetTap,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A `meta` label over a control.
class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpace.xs,
      children: [
        Text(label, style: context.type.meta),
        child,
      ],
    );
  }
}

// ── Goal and pace ─────────────────────────────────────────────────────────────

/// How a weekly pace is judged: `null` is fine, `'warn'` is aggressive,
/// `'danger'` is not recommended. Matches [ProfileCalculations.paceWarning].
String? profilePaceLevel(String goal, double rate) {
  if (goal == 'lose') {
    if (rate >= 1.0) return 'danger';
    if (rate > 0.5) return 'warn';
  } else if (goal == 'build') {
    if (rate >= 0.75) return 'danger';
    if (rate > 0.25) return 'warn';
  }
  return null;
}

/// The colour for a pace level: `success`, `warning` or `danger`.
Color profileLevelColor(BuildContext context, String? level) {
  final c = context.colors;
  return switch (level) {
    'danger' => c.danger,
    'warn' => c.warning,
    _ => c.success,
  };
}

/// The fitness goal, and the weekly pace when losing or building.
class ProfileGoalCard extends StatelessWidget {
  const ProfileGoalCard({
    super.key,
    required this.goal,
    required this.onGoalChanged,
    required this.weeklyRateKg,
    required this.onRateChanged,
  });

  final String goal;
  final ValueChanged<String> onGoalChanged;
  final double weeklyRateKg;
  final ValueChanged<double> onRateChanged;

  static const _goals = [
    ('lose', 'Lose weight'),
    ('build', 'Build muscle'),
    ('maintain', 'Maintain'),
    ('fitness', 'Improve fitness'),
  ];

  // (rate kg/week, label, kcal/day rounded)
  static const _loseOptions = [
    (0.25, 'Gentle', 275),
    (0.5, 'Recommended', 550),
    (0.75, 'Aggressive', 825),
    (1.0, 'Very fast', 1100),
  ];
  static const _buildOptions = [
    (0.1, 'Very lean', 110),
    (0.25, 'Recommended', 275),
    (0.5, 'Aggressive', 550),
    (0.75, 'Very fast', 825),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final hasPace = goal == 'lose' || goal == 'build';
    final options = goal == 'lose' ? _loseOptions : _buildOptions;
    final match = options
        .where((o) => (weeklyRateKg - o.$1).abs() < 0.01)
        .firstOrNull;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Fitness goal'),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (key, label) in _goals)
                Choice(
                  label: label,
                  selected: goal == key,
                  onSelected: (_) => onGoalChanged(key),
                ),
            ],
          ),
          if (hasPace) ...[
            _Labelled(
              label: goal == 'lose' ? 'How fast to lose' : 'How fast to build',
              child: Segmented<double>(
                options: [
                  for (final (rate, _, _) in options)
                    SegmentOption(rate, '$rate kg'),
                ],
                // NaN never equals an option: nothing selected for a rate
                // set elsewhere that is not one of these four.
                selected: match?.$1 ?? double.nan,
                onChanged: onRateChanged,
              ),
            ),
            if (match != null)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: match.$2,
                      style: t.meta.copyWith(
                        color: profileLevelColor(
                          context,
                          profilePaceLevel(goal, match.$1),
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' · ${goal == 'lose' ? '−' : '+'}${match.$3} kcal '
                          'a day',
                      style: t.meta,
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ── Activity level ────────────────────────────────────────────────────────────

/// How active the user is, with the selected level's description.
class ProfileActivityCard extends StatelessWidget {
  const ProfileActivityCard({
    super.key,
    required this.level,
    required this.onChanged,
  });

  final String level;
  final ValueChanged<String> onChanged;

  static const _levels = [
    ('sedentary', 'Sedentary', 'Desk job'),
    ('light', 'Light', '1–3×/wk'),
    ('moderate', 'Moderate', '3–5×/wk'),
    ('active', 'Active', '6–7×/wk'),
    ('athletic', 'Athletic', '2×/day'),
  ];

  @override
  Widget build(BuildContext context) {
    final selected = _levels.where((l) => l.$1 == level).firstOrNull;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          CardHeader(label: 'Activity level', value: selected?.$3),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (key, label, _) in _levels)
                Choice(
                  label: label,
                  selected: level == key,
                  onSelected: (_) => onChanged(key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Estimates ─────────────────────────────────────────────────────────────────

/// BMI with its verdict, daily calories and macros.
class ProfileEstimatesCard extends StatelessWidget {
  const ProfileEstimatesCard({super.key, required this.calc});

  final ProfileCalculations calc;

  /// Verdict colour for a BMI: green inside the healthy band, gold just
  /// outside it, red when obese.
  static Color bmiColor(BuildContext context, double bmi) {
    final c = context.colors;
    if (bmi < 18.5) return c.warning;
    if (bmi < 25) return c.success;
    if (bmi < 30) return c.warning;
    return c.danger;
  }

  @override
  Widget build(BuildContext context) {
    final verdict = bmiColor(context, calc.bmi);
    final healthy = calc.bmi >= 18.5 && calc.bmi < 25;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const CardHeader(label: 'Your estimates'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  label: 'BMI',
                  value: calc.bmi.toStringAsFixed(1),
                  caption: calc.bmiCategory,
                  captionColor: verdict,
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'Daily calories',
                  value: calc.dailyCalories.round().toString(),
                  unit: 'kcal',
                  caption: calc.goalLabel,
                ),
              ),
            ],
          ),
          RangeBar(
            value: calc.bmi,
            low: 18.5,
            high: 25,
            max: 35,
            color: healthy ? null : verdict,
            labels: const ('Under', 'Healthy', 'Over'),
          ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'Protein',
                  value: calc.proteinG.round().toString(),
                  unit: 'g/day',
                ),
              ),
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'Carbs',
                  value: calc.carbsG.round().toString(),
                  unit: 'g/day',
                ),
              ),
              Expanded(
                child: StatBlock(
                  small: true,
                  label: 'Fat',
                  value: calc.fatG.round().toString(),
                  unit: 'g/day',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Pace warning ──────────────────────────────────────────────────────────────

/// Shown when the chosen pace is aggressive (`warn`) or not recommended
/// (`danger`). Only the verdict line carries the colour.
class ProfilePaceWarningCard extends StatelessWidget {
  const ProfilePaceWarningCard({
    super.key,
    required this.level,
    required this.goal,
  });

  final String level; // 'warn' | 'danger'
  final String goal;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final isDanger = level == 'danger';
    final message = isDanger
        ? (goal == 'lose'
              ? 'A deficit this large risks muscle loss, fatigue, and nutrient deficiencies. Most health guidelines cap weight loss at 0.5–1 kg/week.'
              : 'A surplus this large will lead to significant fat gain alongside muscle. A lean bulk is typically 0.1–0.25 kg/week.')
        : (goal == 'lose'
              ? 'This is on the aggressive side. You may experience hunger and some muscle loss. Manageable for most people, but listen to your body.'
              : 'A faster bulk means more fat gain alongside muscle. This is fine if you plan to cut later.');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.xs,
        children: [
          Text(
            isDanger ? 'Not recommended' : 'Heads up',
            style: t.headline.copyWith(
              color: profileLevelColor(context, level),
            ),
          ),
          Text(message, style: t.body),
          const SizedBox(height: AppSpace.xs),
          Text('You can still proceed — this is your choice.', style: t.meta),
        ],
      ),
    );
  }
}

// ── Timeline ──────────────────────────────────────────────────────────────────

/// Weeks to reach the target weight at the chosen pace.
class ProfileTimelineCard extends StatelessWidget {
  const ProfileTimelineCard({super.key, required this.calc});

  final ProfileCalculations calc;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final weeks = calc.estimatedWeeks!;
    final isLosing = calc.fitnessGoal == 'lose';
    final targetStr = '${calc.targetWeightKg.toStringAsFixed(1)} kg';
    final totalDiff = (calc.weightKg - calc.targetWeightKg).abs();
    final rate = calc.weeklyRateKg < 0.15
        ? calc.weeklyRateKg.toStringAsFixed(2)
        : calc.weeklyRateKg
              .toStringAsFixed(2)
              .replaceAll(RegExp(r'0+$'), '')
              .replaceAll(RegExp(r'\.$'), '');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          CardHeader(label: 'Your timeline', value: calc.estimatedDateLabel),
          StatBlock(
            value: weeks.round().toString(),
            unit: 'weeks to reach $targetStr',
          ),
          Text(
            '${calc.weightKg.toStringAsFixed(1)} kg now · $targetStr goal',
            style: t.meta,
          ),
          Text(
            'At $rate kg/week · ${(calc.dailyCalories - calc.tdee).abs().round()} kcal ${isLosing ? 'deficit' : 'surplus'}/day · ${totalDiff.toStringAsFixed(1)} kg to go',
            style: t.meta,
          ),
        ],
      ),
    );
  }
}
