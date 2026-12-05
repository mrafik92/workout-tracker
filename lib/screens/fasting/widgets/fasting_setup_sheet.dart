import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/fasting.dart';
import '../../../providers/fasting_actions.dart';
import '../../../providers/fasting_providers.dart';
import '../../../utils/fasting_calculations.dart';
import '../../../utils/weight_goal_calculations.dart';
import '../../../widgets/ui/ui.dart';
import '../fasting_format.dart';
import '../fasting_plan_basis.dart';
import 'fast_edit_sheet.dart';
import 'fast_time_sheet.dart';

/// Opens the "Fasting schedule" sheet (spec §6.3), seeded from the saved
/// schedule. Returns true once saved.
Future<bool?> showFastingSetupSheet(BuildContext context) =>
    showAppSheet<bool>(context, builder: (_) => const FastingSetupSheet());

const _weekdayShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// The timed-fast choices of the sheet, in order; null is "None".
const _timedOptions = <FastingProtocol?>[
  null,
  FastingProtocol.sixteenEight,
  FastingProtocol.eighteenSix,
  FastingProtocol.twentyFour,
  FastingProtocol.omad,
  FastingProtocol.custom,
];

const int _defaultStartMinute = 20 * 60;
const int _defaultCustomHours = 24;

class FastingSetupSheet extends ConsumerStatefulWidget {
  const FastingSetupSheet({super.key, this.initial});

  /// The schedule to edit; the saved one when null.
  final FastingSchedule? initial;

  @override
  ConsumerState<FastingSetupSheet> createState() => _FastingSetupSheetState();
}

class _FastingSetupSheetState extends ConsumerState<FastingSetupSheet> {
  FastingProtocol? _protocol;
  int _customHours = _defaultCustomHours;
  int _startMinute = _defaultStartMinute;
  int _daysMask = 0;
  FastDayType _dayType = FastDayType.modified;
  int _dayKcal = kDefaultModifiedFastDayKcal;
  FastingCalorieMode _mode = FastingCalorieMode.rebank;
  bool _reminders = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.initial ?? ref.read(fastingScheduleModelProvider);
    if (s == null) {
      // A new schedule starts on the most common protocol.
      _protocol = FastingProtocol.sixteenEight;
      return;
    }
    final p = s.protocol;
    final target = s.defaultTargetMinutes;
    // 24 h and 36 h are not on the sheet: they edit as a custom length.
    if (p != null && !_timedOptions.contains(p)) {
      _protocol = FastingProtocol.custom;
    } else {
      _protocol = p;
    }
    if (_protocol == FastingProtocol.custom && target != null) {
      _customHours = (target / 60).round().clamp(1, 72);
    }
    _startMinute = s.startMinuteOfDay ?? _defaultStartMinute;
    _daysMask = s.fastDaysMask & 0x7f;
    _dayType = s.plannedFastDayType;
    _dayKcal = s.fastDayKcal ?? kDefaultModifiedFastDayKcal;
    _mode = s.calorieMode;
    _reminders = s.remindersEnabled;
  }

  FastingSchedule get _draft => FastingSchedule(
    protocol: _protocol,
    targetMinutes: _protocol == FastingProtocol.custom
        ? _customHours * 60
        : null,
    startMinuteOfDay: _protocol == null ? null : _startMinute,
    fastDaysMask: _daysMask,
    fastDayType: _daysMask == 0 ? null : _dayType,
    fastDayKcal: _daysMask != 0 && _dayType == FastDayType.modified
        ? _dayKcal
        : null,
    calorieMode: _mode,
    remindersEnabled: _reminders,
  );

  Future<void> _pickStart() async {
    final picked = await showMinuteOfDaySheet(
      context,
      title: 'Usually starts',
      initial: _startMinute,
    );
    if (picked != null && mounted) setState(() => _startMinute = picked);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref.read(fastingActionsProvider).saveSchedule(_draft);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final basis = ref.watch(fastingPlanBasisProvider);
    final draft = _draft;
    final hasDays = _daysMask != 0;
    return AppSheet(
      title: 'Fasting schedule',
      primary: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save',
        onPressed: _saving ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.lg,
        children: [
          // ── Timed fast ──
          LabeledField(
            label: 'Timed fast',
            child: Segmented<FastingProtocol?>(
              options: [
                for (final p in _timedOptions)
                  SegmentOption(p, p?.label ?? 'None'),
              ],
              selected: _protocol,
              onChanged: (p) => setState(() => _protocol = p),
            ),
          ),
          if (_protocol == FastingProtocol.custom) ...[
            LabeledField(
              label: 'Length',
              child: ValueField(
                value: '$_customHours',
                unit: 'h',
                semanticLabel: 'Fast length',
                onDecrement: _customHours > 1
                    ? () => setState(() => _customHours--)
                    : null,
                onIncrement: _customHours < 72
                    ? () => setState(() => _customHours++)
                    : null,
              ),
            ),
            if (_customHours * 60 > kFastingSafetyInlineMinutes)
              Text(kFastingSafetyNote, style: t.meta),
          ],
          if (_protocol != null)
            LabeledField(
              label: 'Usually starts',
              child: ValueField(
                value: minuteOfDay(_startMinute),
                semanticLabel: 'Usually starts',
                onTap: _pickStart,
              ),
            ),

          // ── Fast days ──
          LabeledField(
            label: 'Fast days',
            child: Row(
              spacing: AppSpace.xs,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Semantics(
                      label: _weekdayNames[i],
                      child: Choice(
                        label: _weekdayShort[i],
                        fill: true,
                        selected: _daysMask & (1 << i) != 0,
                        onSelected: (_) => setState(() => _daysMask ^= 1 << i),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasDays) ...[
            LabeledField(
              label: 'Fast day type',
              child: Segmented<FastDayType>(
                options: [
                  for (final ty in FastDayType.values)
                    SegmentOption(ty, fastDayTypeLabel(ty)),
                ],
                selected: _dayType,
                onChanged: (ty) => setState(() => _dayType = ty),
              ),
            ),
            if (_dayType == FastDayType.modified)
              LabeledField(
                label: 'Fast day calories',
                child: FastDayKcalField(
                  kcal: _dayKcal,
                  onChanged: (v) => setState(() => _dayKcal = v),
                ),
              ),
          ],

          // ── Calories ──
          if (basis != null && hasDays)
            FastingCaloriesSection(
              basis: basis,
              schedule: draft,
              onModeChanged: (m) => setState(() => _mode = m),
            ),

          // ── Reminders ──
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reminders', style: t.body),
                    Text(
                      'When a fast is due and when it reaches its goal',
                      style: t.meta,
                    ),
                  ],
                ),
              ),
              Switch(
                value: _reminders,
                onChanged: (v) => setState(() => _reminders = v),
              ),
            ],
          ),
          Text(kFastingSafetyNote, style: t.meta),
        ],
      ),
    );
  }
}

/// The setup sheet's Calories block (spec §6.3): the mode choice (lose
/// plans only) and a live preview. `rebank`: "Eating days 2,600 kcal · Fast
/// days 500 kcal", plus a note when the eating days hit the cap. `extra`:
/// "Pace 0.50 → 0.89 kg/wk" with the goal setup's pace warning.
class FastingCaloriesSection extends StatelessWidget {
  const FastingCaloriesSection({
    super.key,
    required this.basis,
    required this.schedule,
    required this.onModeChanged,
  });

  final FastingPlanBasis basis;
  final FastingSchedule schedule;
  final ValueChanged<FastingCalorieMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final extra =
        basis.isLose && schedule.calorieMode == FastingCalorieMode.extra;

    final lines = <Widget>[];
    if (extra) {
      final effective = FastingCalculations.effectiveWeeklyRate(
        plannedRateKg: basis.plannedRateKg,
        goalDirection: basis.goalDirection,
        schedule: schedule,
        mode: FastingCalorieMode.extra,
        baseKcal: basis.baseKcal,
      );
      lines.add(
        Text(
          'Pace ${basis.plannedRateKg.toStringAsFixed(2)} → '
          '${effective.toStringAsFixed(2)} kg/wk',
          style: t.body,
        ),
      );
      final level = WeightGoalCalculations.paceWarningFor('lose', effective);
      if (level != null) {
        final danger = level == 'danger';
        lines.add(
          Text(
            danger
                ? 'Not recommended. This pace is not recommended for safe, '
                      'sustainable progress.'
                : 'Heads up. This pace may be aggressive.',
            style: t.meta.copyWith(
              color: danger ? c.danger : c.gold,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
    } else {
      // A week with nothing logged yet: the schedule's plan on its own.
      final weekStart = fastingAddDays(fastingWeekStartOf(DateTime.now()), 7);
      final targets = FastingCalculations.dayTargets(
        weekStart: weekStart,
        baseKcal: basis.baseKcal,
        schedule: schedule,
        days: const [],
        mode: FastingCalorieMode.rebank,
        goalDirection: basis.goalDirection,
        now: weekStart,
      );
      final eating = targets.where((d) => !d.isFastDay).toList();
      final type = schedule.plannedFastDayType;
      if (!type.reducesCalories) {
        lines.add(
          Text(
            'Time-restricted days keep your ${kcal(basis.baseKcal)} kcal.',
            style: t.body,
          ),
        );
      } else {
        final eatingKcal = eating.isEmpty ? null : eating.first.kcal;
        lines.add(
          Text(
            [
              if (eatingKcal != null) 'Eating days ${kcal(eatingKcal)} kcal',
              'Fast days ${kcal(schedule.plannedFastDayKcal ?? 0)} kcal',
            ].join(' · '),
            style: t.body,
          ),
        );
        if (eating.any((d) => d.capped)) {
          final n = schedule.fastDaysPerWeek;
          lines.add(
            Text(
              '$n fast ${n == 1 ? 'day' : 'days'} is more than the week '
              "can make up; you'll lose a little faster.",
              style: t.meta,
            ),
          );
        }
      }
    }

    return LabeledField(
      label: 'Calories',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          if (basis.isLose)
            Segmented<FastingCalorieMode>(
              options: const [
                SegmentOption(
                  FastingCalorieMode.rebank,
                  'Keep my weekly target',
                ),
                SegmentOption(FastingCalorieMode.extra, 'Extra deficit'),
              ],
              selected: schedule.calorieMode,
              onChanged: onModeChanged,
            ),
          ...lines,
        ],
      ),
    );
  }
}
