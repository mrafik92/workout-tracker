import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../providers/home_providers.dart';
import '../../../providers/weight_goal_providers.dart';
import '../../../utils/weight_goal_calculations.dart';
import '../../../utils/weight_goal_ui.dart';
import '../../../widgets/ui/ui.dart';
import 'weight_wheel.dart';

/// Opens the "Log weigh-in" sheet. After saving, the same sheet switches to
/// the coaching status (the verdict in its colour, a plain sentence, the
/// suggested calorie change and actual against expected) per User Story 2.
Future<void> showWeighInSheet(BuildContext context, WidgetRef ref) {
  return showAppSheet<void>(context, builder: (_) => const _WeighInSheet());
}

class _WeighInSheet extends ConsumerStatefulWidget {
  const _WeighInSheet();

  @override
  ConsumerState<_WeighInSheet> createState() => _WeighInSheetState();
}

class _WeighInSheetState extends ConsumerState<_WeighInSheet> {
  final _noteCtrl = TextEditingController();
  late double _kg;
  DateTime _date = DateTime.now();
  bool _saving = false;
  WeightGoalProgress? _result;

  @override
  void initState() {
    super.initState();
    // Start the wheel at the last reading (or the plan's start weight), so
    // a typical weigh-in is a small turn away.
    // The hub keeps the full list loaded, so read the newest from it; the
    // latest-weigh-in stream may not have emitted yet.
    final all = ref.read(allBodyweightsProvider).valueOrNull ?? const [];
    final newest = all.isEmpty
        ? ref.read(latestBodyweightProvider).valueOrNull
        : all.reduce((a, b) => b.date.isAfter(a.date) ? b : a);
    final plan = ref.read(weightGoalPlanProvider);
    _kg = snapToWeightWheel(newest?.weightKg ?? plan?.startWeightKg ?? 70);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result != null) return _buildResult(context, result);
    return AppSheet(
      title: 'Log weigh-in',
      primary: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save',
        onPressed: _saving ? null : _save,
      ),
      child: _buildForm(context),
    );
  }

  Widget _buildForm(BuildContext context) {
    final t = context.type;
    final plan = ref.watch(weightGoalPlanProvider);
    final progress = ref.watch(weightGoalProgressProvider);
    final expected = progress.expectedWeightTodayKg;
    final latest = ref.watch(latestBodyweightProvider).valueOrNull;

    final info = expected != null
        ? 'Expected today ${expected.toStringAsFixed(1)} kg'
              '${latest != null ? ' · Last ${latest.weightKg.toStringAsFixed(1)} kg' : ''}'
        : latest != null
        ? 'Last ${latest.weightKg.toStringAsFixed(1)} kg'
        : 'No previous readings yet';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.md,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StatBlock(
                value: _kg.toStringAsFixed(1),
                unit: 'kg',
                caption: plan != null ? info : null,
              ),
            ),
            // The change from the last reading, once the wheel moves.
            if (latest != null && (_kg - latest.weightKg).abs() >= 0.05)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Delta.of(
                  _kg - latest.weightKg,
                  suffix: ' kg',
                  higherIsBetter: higherWeightIsBetter(
                    plan?.goalDirection ?? 'maintain',
                  ),
                ),
              ),
          ],
        ),
        WeightWheel(
          initialKg: _kg,
          onChanged: (kg) => setState(() => _kg = kg),
        ),
        LabeledField(
          label: 'Date',
          child: ValueField(
            value: DateFormat('EEE, d MMM y').format(_date),
            semanticLabel: 'Date',
            onTap: _pickDate,
          ),
        ),
        LabeledField(
          label: 'Note',
          hint: 'optional',
          child: TextField(
            controller: _noteCtrl,
            style: t.body,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final kg = _kg;
    if (kg <= 0) return;

    setState(() => _saving = true);
    final notes = _noteCtrl.text.trim();
    await ref
        .read(weightGoalActionsProvider)
        .logWeighIn(
          weightKg: kg,
          date: _date,
          notes: notes.isEmpty ? null : notes,
        );

    if (!mounted) return;
    // Re-evaluate coaching status with the freshly logged entry included.
    final plan = ref.read(weightGoalPlanProvider);
    final weighIns = ref.read(allBodyweightsProvider).valueOrNull ?? const [];
    final result = WeightGoalCalculations.evaluate(
      plan: plan,
      weighIns: weighIns,
    );
    setState(() {
      _saving = false;
      _result = result;
    });
  }

  Widget _buildResult(BuildContext context, WeightGoalProgress result) {
    final t = context.type;
    final style = WeightGoalStatusStyle.of(result.verdict, context.colors);
    return AppSheet(
      title: 'Weigh-in saved',
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.xs,
            children: [
              Text(
                style.label,
                style: t.body.copyWith(
                  color: style.color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(result.message, style: t.body),
              if (result.suggestedKcalDelta != null)
                Text(
                  kcalAdviceText(result),
                  style: t.meta.copyWith(
                    color: style.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (result.trendWeightKg != null &&
              result.expectedWeightTodayKg != null)
            Row(
              children: [
                Expanded(
                  child: StatBlock(
                    small: true,
                    label: 'Actual (trend)',
                    value: result.trendWeightKg!.toStringAsFixed(1),
                    unit: 'kg',
                  ),
                ),
                Expanded(
                  child: StatBlock(
                    small: true,
                    label: 'Expected',
                    value: result.expectedWeightTodayKg!.toStringAsFixed(1),
                    unit: 'kg',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
