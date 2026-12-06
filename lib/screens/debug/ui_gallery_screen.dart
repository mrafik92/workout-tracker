import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/exercise_motions.dart';
import '../../providers/theme_provider.dart';
import '../../theme/app_theme.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../widgets/ui/ui.dart';
import '../log/widgets/circuit_strip.dart';
import '../log/widgets/finish_view.dart';
import '../log/widgets/hold_view.dart';
import '../log/widgets/lift_view.dart';
import '../log/widgets/plan_sheet.dart';
import '../log/widgets/rest_view.dart';
import '../log/widgets/rir_row.dart';
import '../log/widgets/session_top_bar.dart';
import '../log/widgets/set_up_view.dart';
import '../log/widgets/stage_motion.dart';

/// Debug-only catalogue of the UI kit (`lib/widgets/ui/`): every component
/// in every state, with realistic content, so it can be judged on a device.
/// Reached from Hub → Developer in debug builds. The "Light" / "Dark"
/// action previews the other theme without changing the app setting.
class UiGalleryScreen extends ConsumerStatefulWidget {
  const UiGalleryScreen({super.key});

  @override
  ConsumerState<UiGalleryScreen> createState() => _UiGalleryScreenState();
}

class _UiGalleryScreenState extends ConsumerState<UiGalleryScreen> {
  /// Null follows the app theme; otherwise previews this brightness.
  Brightness? _preview;

  @override
  Widget build(BuildContext context) {
    final appBrightness = Theme.of(context).brightness;
    final brightness = _preview ?? appBrightness;
    final theme = brightness == appBrightness
        ? Theme.of(context)
        : (brightness == Brightness.dark
              ? AppThemeData.dark(
                  ref.watch(themeProvider).accent,
                  ref.watch(themeProvider).background,
                )
              : AppThemeData.light(ref.watch(themeProvider).accent));
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.background,
          body: Column(
            children: [
              ScreenHeader.pushed(
                title: 'Component gallery',
                meta:
                    'UI kit · ${brightness == Brightness.dark ? 'dark' : 'light'}',
                trailing: TextAction(
                  label: brightness == Brightness.dark ? 'Light' : 'Dark',
                  large: true,
                  onPressed: () => setState(
                    () => _preview = brightness == Brightness.dark
                        ? Brightness.light
                        : Brightness.dark,
                  ),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: const _GalleryBody(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GalleryBody extends StatefulWidget {
  const _GalleryBody();

  @override
  State<_GalleryBody> createState() => _GalleryBodyState();
}

class _GalleryBodyState extends State<_GalleryBody> {
  final _supplements = {
    'Creatine': true,
    '10k steps': true,
    'Stretch 10 min': false,
  };
  final _setsDone = [true, true, false];
  int _focusedSet = 2;
  String _chart = 'volume';
  String _range = '4w';
  final _muscles = {'Chest', 'Back'};
  final _days = {0, 2, 4};
  bool _darkSwitch = true;
  bool _reminder = false;
  int _tab = 0;
  double _rest = 0.62;
  int _targetSets = 3;
  final _counter = TextEditingController(text: '12');

  @override
  void dispose() {
    _counter.dispose();
    super.dispose();
  }

  void _stepCounter(int by) {
    final n = (int.tryParse(_counter.text) ?? 0) + by;
    setState(() => _counter.text = '${n < 1 ? 1 : n}');
  }

  static const _muscleNames = [
    'Chest',
    'Back',
    'Shoulders',
    'Biceps',
    'Triceps',
    'Quads',
    'Hamstrings',
    'Glutes',
    'Calves',
    'Core',
  ];
  static const _sets = [('77.5', '9'), ('80', '8'), ('80', '8')];
  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    const gap = SizedBox(height: AppSpace.cardGap);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.xs,
        AppSpace.gutter,
        MediaQuery.paddingOf(context).bottom + 32,
      ),
      children: [
        // ── Tokens ────────────────────────────────────────────────────────
        const GroupLabel('Colour tokens'),
        AppCard(
          child: Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.md,
            children: [
              _Swatch('background', c.background),
              _Swatch('surface', c.surface),
              _Swatch('surfaceHigh', c.surfaceHigh),
              _Swatch('sheet', c.sheet),
              _Swatch('text', c.text),
              _Swatch('textMuted', c.textMuted),
              _Swatch('textFaint', c.textFaint),
              _Swatch('cta', c.cta),
              _Swatch('accent', c.accent),
              _Swatch('success', c.success),
              _Swatch('danger', c.danger),
              _Swatch('gold', c.gold),
              _Swatch('tabBar', c.tabBar),
              _Swatch('tabSelected', c.tabSelected),
            ],
          ),
        ),
        const GroupLabel('Type scale'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              Text('Today', style: t.display),
              Text('Pull Day A', style: t.title),
              Text('Barbell Row', style: t.headline),
              Text('Incline DB Press', style: t.body),
              Text('3 sets · 6–10 reps · target RIR 2', style: t.meta),
              Text('NEXT WORKOUT', style: t.eyebrow),
              Text('18.4 t', style: t.stat),
              Text('62.5 kg × 8', style: t.statSmall),
              Text('Start workout', style: t.button),
              Text('Show all 5', style: t.link),
              Text('Mon  Tue  Wed  0  50  100', style: t.axis),
            ],
          ),
        ),

        // ── Today cards ───────────────────────────────────────────────────
        const GroupLabel('Today cards'),
        AppCard.hero(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardHeader(
                label: 'Next workout',
                eyebrow: true,
                trailing: TextAction(
                  label: 'Switch',
                  onPressed: () => _snack('Switch workout'),
                ),
              ),
              Text('Pull Day A', style: t.title),
              const SizedBox(height: 2),
              Text('Week 4 · Last done 6 days ago', style: t.meta),
              const SizedBox(height: AppSpace.lg),
              PrimaryButton(
                label: 'Start workout',
                onPressed: () => _snack('Start workout'),
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          onTap: () => _snack('Open progressive overload'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              const CardHeader(
                label: 'Progressive overload',
                trailing: Delta.up('25% vs week 1'),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Expanded(
                    child: StatBlock(
                      value: '13 / 13',
                      unit: 'progressed',
                      caption: '13 weight up · 0 reps up · 0 held',
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  SizedBox(
                    width: 76,
                    child: MiniBars(
                      values: const [9, 11, 13],
                      dimmed: const {0, 1},
                      height: 52,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              const CardHeader(
                label: 'Volume this week',
                trailing: Delta.up('6.2%'),
              ),
              const StatBlock(value: '18.4', unit: 't'),
              const MiniBars(values: [6.1, 7.4, null, 5.9, null, null, null]),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              const CardHeader(
                label: 'PRs this week',
                trailing: StatusBadge.pr(label: '5'),
              ),
              for (final (name, set) in const [
                ('Bench Press', '62.5 kg × 8'),
                ('Overhead Press', '40 kg × 8'),
                ('Incline DB Press', '22.5 kg × 10'),
              ])
                Row(
                  children: [
                    Expanded(child: Text(name, style: t.body)),
                    Text(set, style: t.meta),
                  ],
                ),
              TextAction(
                label: 'Show all 5',
                dense: true,
                onPressed: () => _snack('Show all'),
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardHeader(
                label: 'Supplements',
                value:
                    '${_supplements.values.where((v) => v).length} / ${_supplements.length}',
              ),
              const SizedBox(height: AppSpace.xs),
              for (final e in _supplements.entries)
                ListRow(
                  icon: Icons.medication_outlined,
                  title: e.key,
                  done: e.value,
                  trailing: DoneToggle(
                    value: e.value,
                    semanticLabel: e.key,
                    onChanged: (v) => setState(() => _supplements[e.key] = v),
                  ),
                ),
            ],
          ),
        ),

        // ── Workout ───────────────────────────────────────────────────────
        const GroupLabel('During a workout'),
        AppCard(
          child: Row(
            children: [
              GestureDetector(
                onTap: () =>
                    setState(() => _rest = _rest <= 0.1 ? 1 : _rest - 0.2),
                child: RingTimer(progress: _rest, label: '1:12'),
              ),
              const SizedBox(width: AppSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rest', style: t.headline),
                    const SizedBox(height: 2),
                    Text('Next: Barbell Row · set 3', style: t.meta),
                  ],
                ),
              ),
              TextAction(
                label: 'Skip',
                onPressed: () => _snack('Rest skipped'),
              ),
            ],
          ),
        ),
        gap,
        // RingTimer.large: the circuit countdown before an autopilot set.
        AppCard(
          child: Center(
            child: Column(
              spacing: AppSpace.sm,
              children: [
                Text('AUTOPILOT', style: t.eyebrow),
                RingTimer.large(progress: 2 / 3, label: '2'),
                Text('Get ready', style: t.meta),
              ],
            ),
          ),
        ),
        gap,
        // RingTimer.large with a caption: the fasting hero, running and
        // with its target reached (`complete` turns the arc green).
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              RingTimer.large(
                progress: 14.3 / 16,
                label: '14:20',
                caption: 'of 16 h',
              ),
              RingTimer.large(
                progress: 1,
                label: '16:05',
                caption: 'Goal reached',
                complete: true,
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Barbell Row', style: t.headline)),
                  const StatusBadge.pr(),
                  IconAction.bare(
                    icon: Icons.more_horiz,
                    tooltip: 'Exercise actions',
                    onPressed: () => _snack('Exercise actions'),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('3 sets · 6–10 reps · target RIR 2', style: t.meta),
              Text('Last: 77.5 kg × 9 · RIR 2', style: t.meta),
              const SizedBox(height: AppSpace.md),
              for (final (i, (kg, reps)) in _sets.indexed) ...[
                if (i > 0) const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    SizedBox(width: 20, child: Text('${i + 1}', style: t.meta)),
                    Expanded(
                      flex: 2,
                      child: ValueField(
                        value: kg,
                        unit: 'kg',
                        focused: _focusedSet == i,
                        dim: !_setsDone[i] && _focusedSet != i,
                        semanticLabel: 'Weight, set ${i + 1}',
                        onTap: () => setState(() => _focusedSet = i),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      flex: 3,
                      child: ValueField(
                        value: reps,
                        unit: 'reps',
                        dim: !_setsDone[i] && _focusedSet != i,
                        semanticLabel: 'Reps, set ${i + 1}',
                        onTap: () => setState(() => _focusedSet = i),
                        // The current set carries the ±1 stepper.
                        onDecrement: _focusedSet == i
                            ? () => _snack('Reps −1')
                            : null,
                        onIncrement: _focusedSet == i
                            ? () => _snack('Reps +1')
                            : null,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    SizedBox(
                      width: 44,
                      child: Center(
                        child: DoneToggle(
                          value: _setsDone[i],
                          size: _focusedSet == i ? 44 : 36,
                          semanticLabel: 'Set ${i + 1} done',
                          onChanged: (v) => setState(() => _setsDone[i] = v),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              Text(
                'Suggested: 80 kg × 6–8',
                style: t.body.copyWith(
                  color: c.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpace.md),
              SecondaryButton(
                label: 'Add set',
                icon: Icons.add_rounded,
                onPressed: () => _snack('Set added'),
              ),
            ],
          ),
        ),
        gap,
        for (final (name, meta) in const [
          ('Pull Up', '3 sets · 6–10 reps'),
          ('Face Pull', '3 sets · 12–15 reps'),
        ]) ...[
          AppCard(
            onTap: () => _snack(name),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: t.headline),
                      const SizedBox(height: 2),
                      Text(meta, style: t.meta),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: c.textFaint, size: 20),
              ],
            ),
          ),
          gap,
        ],

        // ── Program setup ─────────────────────────────────────────────────
        const GroupLabel('Program setup'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Push Day A', style: t.headline),
              Text('5 exercises', style: t.meta),
              const SizedBox(height: AppSpace.sm),
              for (final (name, rx) in const [
                ('Bench Press', '3 × 6–10 · RIR 2'),
                ('Overhead Press', '3 × 8–10'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(name, style: t.body)),
                      Text(rx, style: t.meta),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpace.xs),
              const Divider(),
              GroupLabel.inCard(
                'Finisher',
                trailing: Text('3 rounds', style: t.meta),
              ),
              Row(
                children: [
                  Expanded(child: Text('Push Up', style: t.body)),
                  Text('12 reps', style: t.meta),
                ],
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.md,
            children: [
              LabeledField(
                label: 'Sets',
                child: ValueField(
                  value: '$_targetSets',
                  unit: _targetSets == 1 ? 'set' : 'sets',
                  onDecrement: _targetSets > 1
                      ? () => setState(() => _targetSets--)
                      : null,
                  onIncrement: () => setState(() => _targetSets++),
                ),
              ),
              const LabeledField(
                label: 'Coaching note',
                hint: 'optional',
                child: TextField(
                  decoration: InputDecoration(hintText: 'Pause 1 s at chest'),
                ),
              ),
            ],
          ),
        ),
        gap,

        // ── Hub rows ──────────────────────────────────────────────────────
        const GroupLabel('Hub rows'),
        AppCard.rows(
          children: [
            ListRow(
              leading: const IconTile(icon: Icons.person_rounded, circle: true),
              title: 'Set up your profile',
              subtitle: 'Height, weight, units',
              onTap: () => _snack('Profile'),
            ),
          ],
        ),
        const GroupLabel('Training'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.fitness_center_rounded,
              title: 'Programs',
              subtitle: 'Push Pull Legs · week 4',
              onTap: () => _snack('Programs'),
            ),
            ListRow(
              icon: Icons.bolt_rounded,
              iconActive: true,
              title: 'Flash workouts',
              onTap: () => _snack('Flash workouts'),
            ),
            ListRow(
              icon: Icons.menu_book_rounded,
              title: 'Exercises',
              value: '181',
              onTap: () => _snack('Exercises'),
            ),
            ListRow(
              icon: Icons.history_rounded,
              title: 'History',
              value: '10 sessions',
              onTap: () => _snack('History'),
            ),
          ],
        ),
        const GroupLabel('Appearance'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.dark_mode_outlined,
              title: 'Dark mode',
              trailing: Switch(
                value: _darkSwitch,
                onChanged: (v) => setState(() => _darkSwitch = v),
              ),
            ),
            ListRow(
              icon: Icons.notifications_none_rounded,
              title: 'Weigh-in reminder',
              subtitle: 'Mondays at 07:30',
              trailing: Switch(
                value: _reminder,
                onChanged: (v) => setState(() => _reminder = v),
              ),
            ),
          ],
        ),

        const GroupLabel('Data'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.delete_outline_rounded,
              title: 'Clear all sessions & PRs',
              subtitle: 'Permanently removes workout history',
              destructive: true,
              onTap: () => _snack('Clear history'),
            ),
          ],
        ),

        // ── Data ──────────────────────────────────────────────────────────
        const GroupLabel('Data'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Segmented<String>(
                options: const [
                  SegmentOption('volume', 'Volume'),
                  SegmentOption('strength', 'Strength'),
                  SegmentOption('weight', 'Weight'),
                ],
                selected: _chart,
                onChanged: (v) => setState(() => _chart = v),
              ),
              const SizedBox(height: AppSpace.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Expanded(
                    child: StatBlock(value: '77.5', unit: 'kg'),
                  ),
                  Delta.of(2.5, suffix: ' kg'),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Sparkline(
                values: switch (_chart) {
                  'volume' => const [70, 71, 70.5, 73, 74, 76, 77.5],
                  'strength' => const [92, 95, 94, 98, 101, 103, 104],
                  _ => const [84.2, 83.9, 83.1, 83.4, 82.6, 82.0, 81.7],
                },
                // Weight: the plan's line, dashed under the weigh-ins.
                guide: _chart == 'weight'
                    ? const [84.2, 83.8, 83.4, 83.0, 82.6, 82.2, 81.8]
                    : null,
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StatBlock(value: '62%', unit: 'progressed'),
              const SizedBox(height: AppSpace.md),
              Builder(
                builder: (context) {
                  final c = context.colors;
                  final parts = [
                    BreakdownPart(
                      value: 6,
                      label: 'weight up',
                      color: c.success,
                      onTap: () => _snack('Weight up'),
                    ),
                    BreakdownPart(
                      value: 2,
                      label: 'reps up',
                      color: c.accent,
                      onTap: () => _snack('Reps up'),
                    ),
                    BreakdownPart(
                      value: 3,
                      label: 'held',
                      color: c.textFaint,
                      textColor: c.textMuted,
                      onTap: () => _snack('Held'),
                    ),
                    BreakdownPart(
                      value: 2,
                      label: 'dropped',
                      color: c.danger,
                      onTap: () => _snack('Dropped'),
                    ),
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BreakdownBar(parts: parts),
                      const SizedBox(height: AppSpace.xs),
                      BreakdownLegend(parts: parts),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              CardHeader(label: 'Sets per day', value: 'Week 4'),
              Segmented<String>(
                options: const [
                  SegmentOption('1w', '1W'),
                  SegmentOption('4w', '4W'),
                ],
                selected: _range,
                onChanged: (v) => setState(() => _range = v),
              ),
              SizedBox(height: 140, child: _AxisBarChart()),
            ],
          ),
        ),
        gap,
        // A full-size line with date labels and tooltips (exercise history).
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: StatBlock(value: '62.5', unit: 'kg'),
                  ),
                  Delta.up('22.5 kg'),
                ],
              ),
              SizedBox(height: 140, child: _AxisLineChart()),
            ],
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              const CardHeader(label: 'Goals', value: '2 of 3 on track'),
              _labelled(
                'Bench Press · 62.5 of 80 kg',
                const ProgressBar(value: 0.78),
              ),
              _labelled(
                'Daily tasks · 3 of 3 done',
                const ProgressBar.complete(value: 1),
              ),
              _labelled(
                'Back Squat · not started',
                const ProgressBar(value: 0),
              ),
              _labelled(
                'Chest · 6 sets against a 4–20 range',
                const RangeBar(
                  value: 6,
                  low: 4,
                  high: 20,
                  max: 26,
                  labels: ('Low', 'Good', 'High'),
                ),
              ),
              Builder(
                builder: (context) => _labelled(
                  'Lats · 1.5 sets, under range (flagged)',
                  RangeBar(
                    value: 1.5,
                    low: 3,
                    high: 16,
                    max: 21,
                    color: context.colors.gold,
                  ),
                ),
              ),
              Row(
                spacing: AppSpace.sm,
                children: const [
                  Expanded(
                    child: StatBlock(
                      label: 'Best e1RM',
                      value: '104',
                      unit: 'kg',
                      small: true,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      label: 'Sessions',
                      value: '10',
                      small: true,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      label: 'Streak',
                      value: '4',
                      unit: 'wk',
                      small: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.md,
            children: [
              const CardHeader(label: 'Your estimates'),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      label: 'BMI',
                      value: '23.9',
                      caption: 'Normal weight',
                      captionColor: context.colors.success,
                    ),
                  ),
                  const Expanded(
                    child: StatBlock(
                      label: 'Daily calories',
                      value: '1980',
                      unit: 'kcal',
                      caption: 'To lose weight',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const GroupLabel('Wheel picker'),
        AppCard(
          child: WheelPicker(
            height: 176,
            unit: 'kg',
            separators: const ['.'],
            columns: [
              WheelColumn(
                itemCount: 271,
                label: (i) => '${i + 30}',
                initialIndex: 39,
                onChanged: (_) {},
              ),
              WheelColumn(
                itemCount: 2,
                width: 56,
                label: (i) => i == 1 ? '5' : '0',
                initialIndex: 0,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
        gap,
        AppCard(
          child: WheelPicker(
            height: 176,
            separators: const [':'],
            columns: [
              WheelColumn(
                itemCount: 24,
                looping: true,
                label: (i) => i.toString().padLeft(2, '0'),
                initialIndex: 8,
                onChanged: (_) {},
              ),
              WheelColumn(
                itemCount: 60,
                looping: true,
                label: (i) => i.toString().padLeft(2, '0'),
                initialIndex: 30,
                onChanged: (_) {},
              ),
            ],
          ),
        ),

        // ── Controls ──────────────────────────────────────────────────────
        const GroupLabel('Buttons'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              PrimaryButton(
                label: 'Finish workout',
                onPressed: () => _snack('Finish workout'),
              ),
              PrimaryButton(
                label: 'Start workout',
                icon: Icons.play_arrow_rounded,
                onPressed: () => _snack('Start'),
              ),
              const PrimaryButton(
                label: 'Save goal (disabled)',
                onPressed: null,
              ),
              SecondaryButton(
                label: 'Add set',
                icon: Icons.add_rounded,
                onPressed: () => _snack('Add set'),
              ),
              SecondaryButton.destructive(
                label: 'Delete session',
                onPressed: () => _confirmDelete(context),
              ),
              Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextAction(
                    label: 'Show all 5',
                    onPressed: () => _snack('Show all'),
                  ),
                  TextAction(
                    label: 'Add goal',
                    icon: Icons.add_rounded,
                    onPressed: () => _snack('Add goal'),
                  ),
                  const TextAction(label: 'Disabled', onPressed: null),
                  IconAction(
                    icon: Icons.person_rounded,
                    tooltip: 'Profile',
                    onPressed: () => _snack('Profile'),
                  ),
                  IconAction(
                    icon: Icons.flag_rounded,
                    tooltip: 'Add lift goal',
                    onPressed: () => _snack('Goal'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const GroupLabel('Choices'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              const CardHeader(label: 'Muscles worked'),
              Text(
                'First pick is primary (white); the rest are secondary '
                '(soft blue).',
                style: context.type.meta,
              ),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final m in _muscleNames)
                    Choice(
                      label: m,
                      selected: _muscles.contains(m),
                      soft: _muscles.isNotEmpty && _muscles.first != m,
                      onSelected: (on) => setState(
                        () => on ? _muscles.add(m) : _muscles.remove(m),
                      ),
                    ),
                ],
              ),
              const CardHeader(label: 'Reminder days'),
              Row(
                spacing: AppSpace.xs,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Choice(
                        label: _dayNames[i].substring(0, 1),
                        fill: true,
                        selected: _days.contains(i),
                        onSelected: (on) =>
                            setState(() => on ? _days.add(i) : _days.remove(i)),
                      ),
                    ),
                ],
              ),
              const Choice(label: 'Locked', selected: false, onSelected: null),
            ],
          ),
        ),
        const GroupLabel('Badges, deltas, tiles, toggles'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              const Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  StatusBadge.pr(),
                  StatusBadge.pr(label: '5'),
                  StatusBadge(label: 'Done', tone: BadgeTone.success),
                  StatusBadge(label: 'Missed', tone: BadgeTone.danger),
                ],
              ),
              Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.sm,
                children: [
                  const Delta.up('6.2%'),
                  const Delta.down('3%'),
                  Delta.of(2.5, suffix: ' kg'),
                  Delta.of(-1.2, suffix: ' kg'),
                  const Delta.neutral('= 0 held'),
                  // Bodyweight on a cut: a fall is good, a rise is bad.
                  Delta.of(-0.4, suffix: ' kg', higherIsBetter: false),
                  Delta.of(0.3, suffix: ' kg', higherIsBetter: false),
                  // Maintenance: the arrow without a judgement.
                  Delta.of(0.2, suffix: ' kg', higherIsBetter: null),
                ],
              ),
              Row(
                spacing: AppSpace.md,
                children: [
                  const IconTile(icon: Icons.fitness_center_rounded),
                  const IconTile(icon: Icons.bolt_rounded, active: true),
                  const IconTile(icon: Icons.person_rounded, circle: true),
                  const Spacer(),
                  DoneToggle(value: false, onChanged: (_) {}),
                  DoneToggle(value: true, onChanged: (_) {}),
                  const DoneToggle(value: true, onChanged: null),
                ],
              ),
              Row(
                spacing: AppSpace.md,
                children: [
                  DateTile(date: DateTime(2026, 12, 1), active: true),
                  DateTile(date: DateTime(2026, 11, 29)),
                  Expanded(
                    child: Text(
                      'DateTile, for a dated row',
                      style: context.type.meta,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const GroupLabel('Value fields'),
        AppCard(
          child: Column(
            spacing: AppSpace.sm,
            children: [
              Row(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: ValueField(value: '82.5', unit: 'kg', onTap: () {}),
                  ),
                  Expanded(
                    child: ValueField(
                      value: '6',
                      unit: 'reps',
                      focused: true,
                      onTap: () {},
                    ),
                  ),
                ],
              ),
              Row(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: ValueField(value: '', unit: 'kg', onTap: () {}),
                  ),
                  Expanded(
                    child: ValueField(value: '45', unit: 's', onTap: () {}),
                  ),
                ],
              ),
            ],
          ),
        ),

        // CounterField: the reps of a challenge attempt, typed or stepped.
        const GroupLabel('Counter field'),
        AppCard(
          child: CounterField(
            controller: _counter,
            unit: 'reps',
            semanticLabel: 'Reps',
            onDecrement: (int.tryParse(_counter.text) ?? 0) > 1
                ? () => _stepCounter(-1)
                : null,
            onIncrement: () => _stepCounter(1),
            onChanged: (_) => setState(() {}),
          ),
        ),

        // ── Chrome ────────────────────────────────────────────────────────
        const GroupLabel('Screen headers'),
        _Framed(
          child: ScreenHeader(
            title: 'Today',
            trailing: IconAction(
              icon: Icons.person_rounded,
              tooltip: 'Profile',
              onPressed: () => _snack('Profile'),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        _Framed(
          child: ScreenHeader.pushed(
            title: 'Pull Day A',
            meta: 'Week 4 · 24:10',
            onBack: () => _snack('Back'),
            trailing: TextAction(
              label: 'Finish',
              large: true,
              onPressed: () => _snack('Finish'),
            ),
          ),
        ),
        const GroupLabel('Large title header'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.vertical_align_top_rounded,
              title: 'Collapsing large title',
              subtitle: 'Scroll: the button flies into the bar',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _LargeTitleDemo(),
                ),
              ),
            ),
          ],
        ),
        const GroupLabel('Tab bar'),
        AppTabBar(
          glass: false,
          items: const [
            AppTabItem(
              'Today',
              icon: Icons.fitness_center_outlined,
              selectedIcon: Icons.fitness_center_rounded,
            ),
            AppTabItem(
              'Progress',
              icon: Icons.insights_outlined,
              selectedIcon: Icons.insights_rounded,
            ),
            AppTabItem(
              'Hub',
              icon: Icons.grid_view_outlined,
              selectedIcon: Icons.grid_view_rounded,
            ),
          ],
          selectedIndex: _tab,
          onSelected: (i) => setState(() => _tab = i),
        ),
        const GroupLabel('Today rows: round actions and day dots'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.science_outlined,
              title: 'Creatine',
              subtitle: '5 g · idle',
              trailing: RoundAction(
                icon: Icons.check_rounded,
                label: 'Take Creatine',
                onPressed: () => _snack('Take'),
              ),
            ),
            ListRow(
              icon: Icons.bolt_rounded,
              title: 'Quick Abs',
              subtitle: 'In progress · active',
              below: DayDots(
                days: [true, false, true, false, false, true, false],
              ),
              trailing: RoundAction(
                icon: Icons.play_arrow_rounded,
                label: 'Resume Quick Abs',
                state: RoundActionState.active,
                onPressed: () => _snack('Resume'),
              ),
            ),
            ListRow(
              icon: Icons.bolt_rounded,
              title: 'Grip',
              subtitle: 'Done today',
              trailing: RoundAction(
                icon: Icons.play_arrow_rounded,
                label: 'Do Grip again',
                state: RoundActionState.done,
                onPressed: () => _snack('Again'),
              ),
            ),
          ],
        ),
        const GroupLabel('Dashboard section and tiles'),
        CardSection(
          label: 'This week',
          trailing: TextAction(
            label: 'Switch',
            onPressed: () => _snack('Switch'),
          ),
          children: [
            TileRow(
              start: StatTile(
                icon: Icons.trending_up_rounded,
                title: 'Overload',
                value: '9 / 9',
                label: 'Lifts progressed',
                status: Delta.of(25, suffix: '% vs week 1'),
                onTap: () => _snack('Overload'),
              ),
              end: StatTile(
                icon: Icons.monitor_weight_outlined,
                title: 'Bodyweight',
                value: '70.2',
                unit: 'kg',
                label: 'Goal 66 kg',
                onTap: () => _snack('Bodyweight'),
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TileHeader(
                    icon: Icons.star_rounded,
                    color: context.colors.gold,
                    title: 'Personal records',
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text('Back Squat · 100 kg × 5', style: context.type.body),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Backdrop (black background)'),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: SizedBox(
            height: 160,
            child: ColoredBox(
              color: context.colors.background,
              child: const AccentBackdrop(),
            ),
          ),
        ),
        const GroupLabel('Empty state'),
        AppCard(
          child: EmptyState(
            icon: Icons.history_rounded,
            title: 'No sessions yet',
            message: 'Finish a workout to see it here.',
            action: TextAction(
              label: 'Start a workout',
              onPressed: () => _snack('Start a workout'),
            ),
          ),
        ),
        gap,
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.sm,
            children: [
              const CardHeader(label: 'Bodyweight'),
              EmptyState.inline(
                icon: Icons.flag_outlined,
                title: 'Set your weight goal',
                message: 'Get a calorie target and coaching',
                action: TextAction(
                  label: 'Set goal',
                  onPressed: () => _snack('Set goal'),
                ),
              ),
            ],
          ),
        ),

        // ── Exercise figures ──────────────────────────────────────────────
        const GroupLabel('Exercise figures'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.md,
            children: [
              const CardHeader(label: 'Looping, target in accent'),
              Row(
                spacing: AppSpace.sm,
                children: [
                  for (final key in const [
                    'back_squats',
                    'bench_press',
                    'pull_ups',
                  ])
                    Expanded(child: MotionFigure(motion: motionForKey(key)!)),
                ],
              ),
              const CardHeader(label: 'Still thumbnails'),
              Row(
                spacing: AppSpace.sm,
                children: [
                  for (final key in const [
                    'deadlifts',
                    'db_lateral_raises',
                    'bb_curls',
                    'plank',
                    'walking_lunges',
                  ])
                    MotionFigure(
                      motion: motionForKey(key)!,
                      animate: false,
                      size: 44,
                      radius: AppRadius.tile,
                    ),
                ],
              ),
            ],
          ),
        ),

        // ── Sheets, dialogs and stock widgets ─────────────────────────────
        const GroupLabel('Sheets and stock widgets'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.md,
            children: [
              SecondaryButton(
                label: 'Open sheet',
                onPressed: () => _openSheet(context),
              ),
              SecondaryButton(
                label: 'Open list sheet',
                onPressed: () => _openListSheet(context),
              ),
              SecondaryButton(
                label: 'Open dialog',
                onPressed: () => _confirmDelete(context),
              ),
              SecondaryButton(
                label: 'Show snack bar',
                onPressed: () => _snack('Workout saved'),
              ),
              const TextField(
                decoration: InputDecoration(hintText: 'Program name'),
              ),
              const LinearProgressIndicator(value: 0.4),
              const Row(
                children: [
                  SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                ],
              ),
              const Divider(),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.timer_outlined),
                title: Text('Stock ListTile'),
                subtitle: Text('Default rest 2:00'),
                trailing: Text('Edit'),
              ),
            ],
          ),
        ),

        // ── Active session (always the session theme) ─────────────────────
        const GroupLabel('Session floods'),
        const _SessionFloodsDemo(),
        gap,
        const GroupLabel('Numeral stepper'),
        const _NumeralStepperDemo(),
        gap,
        const GroupLabel('Session stages'),
        AppCard.rows(
          children: [
            ListRow(
              icon: Icons.fitness_center_rounded,
              title: 'Session stages',
              subtitle: 'Every stage view under its flood, at phone size',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _SessionStagesPage(),
                ),
              ),
            ),
            ListRow(
              icon: Icons.animation_rounded,
              title: 'Session motion',
              subtitle: 'Each movement of the session, played on demand',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SessionMotionPage(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _labelled(String label, Widget bar) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Text(label, style: context.type.meta),
      bar,
    ],
  );

  Future<void> _openSheet(BuildContext context) async {
    final result = await showAppSheet<String>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Log weigh-in',
        subtitle: 'Morning, before breakfast',
        trailing: TextAction(
          label: 'History',
          onPressed: () => Navigator.of(ctx).pop('history'),
        ),
        primary: PrimaryButton(
          label: 'Save',
          onPressed: () => Navigator.of(ctx).pop('saved'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.md,
          children: [
            Text('Last: 82.0 kg · 3 days ago', style: ctx.type.meta),
            Row(
              spacing: AppSpace.sm,
              children: [
                Expanded(
                  child: ValueField(
                    value: '81.7',
                    unit: 'kg',
                    focused: true,
                    onTap: () {},
                  ),
                ),
                Expanded(
                  child: ValueField(value: '07:30', onTap: () {}),
                ),
              ],
            ),
            const TextField(decoration: InputDecoration(hintText: 'Note')),
          ],
        ),
      ),
    );
    if (result != null) _snack('Sheet closed: $result');
  }

  Future<void> _openListSheet(BuildContext context) async {
    const names = [
      'Back Squat',
      'Barbell Row',
      'Bench Press',
      'Biceps Curl',
      'Deadlift',
      'Face Pull',
      'Hip Thrust',
      'Lat Pulldown',
      'Leg Press',
      'Overhead Press',
      'Pull Up',
      'Romanian Deadlift',
      'Side Plank',
      'Tricep Pushdowns',
    ];
    final picked = await showAppSheet<String>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Add exercise',
        scrollableChild: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TextField(
              decoration: InputDecoration(
                hintText: 'Search exercises',
                prefixIcon: Icon(Icons.search_rounded, size: 20),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: ListView.builder(
                itemCount: names.length,
                itemBuilder: (_, i) => ListRow(
                  title: names[i],
                  subtitle: 'Weighted',
                  chevron: false,
                  onTap: () => Navigator.of(ctx).pop(names[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) _snack('Picked $picked');
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showAppConfirm(
      context,
      title: 'Delete session?',
      message: 'Pull Day A on 3 December and its 14 sets will be removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok == true) _snack('Session deleted');
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color);

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        spacing: AppSpace.xs,
        children: [
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.small),
            ),
          ),
          Text(
            name,
            style: context.type.axis,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// The four session floods ([StateFlood]) draining on a loop (Hold rises),
/// in the session theme whatever the gallery's brightness. Tap to pause.
class _SessionFloodsDemo extends StatefulWidget {
  const _SessionFloodsDemo();

  @override
  State<_SessionFloodsDemo> createState() => _SessionFloodsDemoState();
}

class _SessionFloodsDemoState extends State<_SessionFloodsDemo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drain = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
    value: 1,
  )..reverse(from: 1);

  @override
  void initState() {
    super.initState();
    _drain.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) _drain.reverse(from: 1);
    });
  }

  @override
  void dispose() {
    _drain.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_drain.isAnimating) {
      _drain.stop();
    } else {
      _drain.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppThemeData.session(),
      child: Builder(
        builder: (context) {
          final floods = context.floods;
          final rise = ReverseAnimation(_drain);
          Widget tile(
            String name,
            FloodColors flood,
            Animation<double> level,
            String time,
            String action,
          ) => Expanded(
            child: SizedBox(
              height: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: StateFlood(
                  flood: flood,
                  level: level,
                  child: _FloodSample(stage: name, time: time, action: action),
                ),
              ),
            ),
          );
          return GestureDetector(
            onTap: _toggle,
            child: Column(
              spacing: AppSpace.sm,
              children: [
                Row(
                  spacing: AppSpace.sm,
                  children: [
                    tile('Rest', floods.rest, _drain, '1:12', 'Start set 3'),
                    tile('New best', floods.best, _drain, '1:12', 'Start'),
                  ],
                ),
                Row(
                  spacing: AppSpace.sm,
                  children: [
                    tile('Set up', floods.setUp, _drain, '0:48', "I'm ready"),
                    tile('Hold', floods.hold, rise, '0:27', 'Stop'),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A small stage for the flood demo: every colour from [SessionInk].
class _FloodSample extends StatelessWidget {
  const _FloodSample({
    required this.stage,
    required this.time,
    required this.action,
  });

  final String stage;
  final String time;
  final String action;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(stage, style: t.meta.copyWith(color: ink.muted)),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(time, style: t.sessionStat.copyWith(color: ink.text)),
            ),
          ),
          Row(
            spacing: AppSpace.xs,
            children: [
              Container(
                height: 36,
                width: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ink.inset,
                  borderRadius: BorderRadius.circular(AppRadius.tile),
                ),
                child: Text('+15', style: t.badge.copyWith(color: ink.text)),
              ),
              Expanded(
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ink.primary,
                    borderRadius: BorderRadius.circular(AppRadius.tile),
                  ),
                  child: Text(
                    action,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.badge.copyWith(color: ink.onPrimary),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Weight and reps as [NumeralStepper]s on the session ground: plus and
/// minus step 2.5 kg and 1 rep, a vertical drag steps too, a tap on a
/// numeral shows a snack bar where the screen opens the keypad.
class _NumeralStepperDemo extends StatefulWidget {
  const _NumeralStepperDemo();

  @override
  State<_NumeralStepperDemo> createState() => _NumeralStepperDemoState();
}

class _NumeralStepperDemoState extends State<_NumeralStepperDemo> {
  double _kg = 82.5;
  int _reps = 8;

  String get _kgText =>
      _kg == _kg.roundToDouble() ? _kg.toStringAsFixed(0) : '$_kg';

  void _keypad(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Keypad for $what')));
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppThemeData.session(),
      child: Builder(
        builder: (context) => ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: ColoredBox(
            color: context.colors.background,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.card),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.md,
                children: [
                  Expanded(
                    flex: 3,
                    child: NumeralStepper(
                      value: _kgText,
                      label: 'kg',
                      valueSemantics: 'Weight $_kgText kilograms, tap to type',
                      decrementSemantics: 'Less weight',
                      incrementSemantics: 'More weight',
                      onDecrement: _kg <= 0
                          ? null
                          : () => setState(() => _kg -= 2.5),
                      onIncrement: () => setState(() => _kg += 2.5),
                      onTapValue: () => _keypad('weight'),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: NumeralStepper(
                      value: '$_reps',
                      label: 'reps',
                      valueSemantics: '$_reps reps, tap to type',
                      decrementSemantics: 'Fewer reps',
                      incrementSemantics: 'More reps',
                      onDecrement: _reps <= 1
                          ? null
                          : () => setState(() => _reps--),
                      onIncrement: () => setState(() => _reps++),
                      onTapValue: () => _keypad('reps'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a header sample on the screen background, clipped like a screen
/// top (no status-bar inset).
class _Framed extends StatelessWidget {
  const _Framed({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.control),
    child: MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: child,
    ),
  );
}

class _AxisLineChart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = AppChartStyle.of(context);
    const kg = [40.0, 47.5, 55.0, 62.5];
    const dates = ['Nov 13', 'Nov 19', 'Nov 25', 'Dec 1'];
    return LineChart(
      LineChartData(
        minY: 35,
        maxY: 67.5,
        lineBarsData: [
          // A dashed plan under the data (weight hub: the planned pace).
          s.guideLine(const [FlSpot(0, 40), FlSpot(3, 60)]),
          s.line([
            for (var i = 0; i < kg.length; i++) FlSpot(i.toDouble(), kg[i]),
          ]),
        ],
        titlesData: s.titles(bottom: (i) => dates[i]),
        gridData: s.grid,
        borderData: s.border,
        lineTouchData: s.lineTouch((spot) => '${spot.y} kg'),
      ),
    );
  }
}

class _AxisBarChart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = AppChartStyle.of(context);
    const sets = [14.0, 18.0, 0.0, 16.0, 0.0, 0.0, 0.0];
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return BarChart(
      BarChartData(
        maxY: 20,
        alignment: BarChartAlignment.spaceBetween,
        barGroups: [
          for (var i = 0; i < sets.length; i++)
            s.barGroup(
              i,
              sets[i] == 0 ? 2 : sets[i],
              empty: sets[i] == 0,
              width: 22,
            ),
        ],
        titlesData: s.titles(
          bottom: (i) => days[i],
          left: (v) => v % 10 == 0 ? v.toInt().toString() : '',
          leftReserved: 24,
        ),
        gridData: s.grid,
        borderData: s.border,
        barTouchData: s.noBarTouch,
      ),
    );
  }
}

// ─── Session stages ───────────────────────────────────────────────────────────

/// Every session stage view (session plan S9) at phone size, under its
/// flood at a fixed level, with sample content. The plan sheet opens from
/// the header. Callbacks do nothing.
class _SessionStagesPage extends StatelessWidget {
  const _SessionStagesPage();

  /// The designs' phone (session spec §6): 390 × 844 with its insets.
  static const Size _phone = Size(390, 844);
  static const EdgeInsets _insets = EdgeInsets.only(top: 44, bottom: 34);

  static void _none() {}
  static void _noneInt(int _) {}

  static const _chips = [
    LiftSetChip(label: 'Set 1', state: LiftSetState.done, value: '80 × 8'),
    LiftSetChip(label: 'Set 2', state: LiftSetState.done, value: '82.5 × 7'),
    LiftSetChip(label: 'Set 3', state: LiftSetState.current),
  ];

  Widget _lift({
    required String title,
    required String subtitle,
    required LiftMode mode,
    String? weight,
    String? reps,
    String? time,
    List<LiftSetChip> sets = _chips,
    Widget? circuitStrip,
    String doneLabel = 'Done',
    required String doneSubLabel,
  }) => LiftView(
    title: title,
    subtitle: subtitle,
    mode: mode,
    weight: weight,
    reps: reps,
    time: time,
    historyLine: 'Last time 80 kg × 8 · RIR 2',
    adviceLine: 'Suggested: 82.5 kg × 8 · add weight',
    sets: sets,
    circuitStrip: circuitStrip,
    doneLabel: doneLabel,
    doneSubLabel: doneSubLabel,
    onStep: (_, _) {},
    onTapValue: (_) {},
    onChipTap: _noneInt,
    onDone: _none,
  );

  Widget _rest({
    required String logged,
    bool isNewBest = false,
    String? beats,
    String nextLabel = 'Next · set 3 of 3',
    String? setUpHint,
    String nextValue = '82.5 kg × 8',
    String? nextExercise,
    String? nextDetail,
    String? nextHistory,
    String primaryLabel = 'Start set 3',
  }) => RestView(
    logged: logged,
    isNewBest: isNewBest,
    beats: beats,
    onEditLogged: _none,
    countdown: '1:12',
    total: 'of 2:00',
    rir: RirRow(value: 2, onSelected: _noneInt, target: 2),
    nextLabel: nextLabel,
    setUpHint: setUpHint,
    nextValue: nextValue,
    nextExercise: nextExercise,
    nextDetail: nextDetail,
    nextHistory: nextHistory,
    onAdjust: _noneInt,
    primaryLabel: primaryLabel,
    onPrimary: _none,
  );

  void _openPlan(BuildContext context) {
    showAppSheet<void>(
      context,
      builder: (_) => PlanSheet(
        title: 'Push day A',
        progress: PlanSheet.progressLabel(
          setsDone: 5,
          setsTotal: 15,
          exercisesToGo: 3,
        ),
        elapsed: '27:20',
        items: const [
          PlanItem.exercise(
            id: 0,
            state: PlanItemState.done,
            exercise: PlanExercise(
              name: 'Bench Press',
              summary: '80 kg × 8, 8, 7',
              loggedSets: [
                PlanLoggedSet(index: 0, label: '80 × 8'),
                PlanLoggedSet(index: 1, label: '80 × 8'),
                PlanLoggedSet(index: 2, label: '80 × 7'),
              ],
            ),
          ),
          PlanItem.exercise(
            id: 1,
            state: PlanItemState.current,
            exercise: PlanExercise(
              name: 'Overhead Press',
              summary: 'Set 2 of 3',
              loggedSets: [PlanLoggedSet(index: 0, label: '45 × 8')],
            ),
          ),
          PlanItem.circuit(
            id: 2,
            state: PlanItemState.todo,
            name: 'Finisher',
            summary: '3 rounds',
            exercises: [
              PlanExercise(name: 'Kettlebell Swing', summary: '15 reps'),
              PlanExercise(name: 'Push-Ups', summary: '12 reps'),
            ],
          ),
          PlanItem.exercise(
            id: 3,
            state: PlanItemState.skipped,
            exercise: PlanExercise(name: 'Dips', summary: 'Skipped'),
          ),
        ],
        onReorder: (_, _) {},
        onItemActions: _noneInt,
        onCircuitExerciseActions: (_, _) {},
        onEditSet: (_, _, _) {},
        onAddExercise: _none,
        onFinish: _none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppThemeData.session(),
      child: Builder(
        builder: (context) {
          final floods = context.floods;
          final frames = <(String, FloodColors?, double, _FrameLayout, Widget)>[
            (
              'Lift · weighted',
              null,
              0,
              _FrameLayout.margins,
              _lift(
                title: 'Bench Press',
                subtitle: 'Set 3 of 3 · target RIR 2',
                mode: LiftMode.weighted,
                weight: '82.5',
                reps: '8',
                doneSubLabel: 'Log 82.5 kg × 8',
              ),
            ),
            (
              'Lift · bodyweight',
              null,
              0,
              _FrameLayout.margins,
              _lift(
                title: 'Pull-Ups',
                subtitle: 'Set 3 of 3 · target RIR 1',
                mode: LiftMode.bodyweight,
                reps: '11',
                doneSubLabel: 'Log 11 reps',
              ),
            ),
            (
              'Lift · timed',
              null,
              0,
              _FrameLayout.margins,
              _lift(
                title: 'Plank',
                subtitle: 'Set 2 of 3 · hold',
                mode: LiftMode.timed,
                time: '0:45',
                doneLabel: 'Start',
                doneSubLabel: 'Hold 0:45',
              ),
            ),
            (
              'Lift · circuit',
              null,
              0,
              _FrameLayout.margins,
              _lift(
                title: 'Kettlebell Swing',
                subtitle: 'Round 2 of 3',
                mode: LiftMode.weighted,
                weight: '24',
                reps: '15',
                sets: const [
                  LiftSetChip(
                    label: 'Round 1',
                    state: LiftSetState.done,
                    value: '24 × 15',
                  ),
                  LiftSetChip(label: 'Round 2', state: LiftSetState.current),
                  LiftSetChip(
                    label: 'Round 3',
                    state: LiftSetState.toDo,
                    value: '24 × 15',
                  ),
                ],
                circuitStrip: const CircuitStrip(
                  items: [
                    CircuitStripItem(
                      label: 'Now',
                      title: 'Kettlebell Swing',
                      isCurrent: true,
                    ),
                    CircuitStripItem(label: 'Then', title: 'Push-Ups'),
                    CircuitStripItem(label: 'Then', title: 'Plank'),
                  ],
                ),
                doneSubLabel: 'Log 24 kg × 15 · then Push-Ups',
              ),
            ),
            (
              'Rest',
              floods.rest,
              0.6,
              _FrameLayout.margins,
              _rest(logged: 'Set 2 logged · 82.5 kg × 7'),
            ),
            (
              'Rest · new best',
              floods.best,
              0.6,
              _FrameLayout.margins,
              _rest(
                logged: 'New best · 82.5 kg × 8',
                isNewBest: true,
                beats: 'Beats 80 kg × 8 from 20 Nov',
              ),
            ),
            (
              'Rest · next exercise',
              floods.rest,
              0.4,
              _FrameLayout.margins,
              _rest(
                logged: 'Bench Press done · 82.5 kg × 8, 7, 8',
                nextLabel: 'Next up',
                setUpHint: '1:00 to set up after this rest',
                nextValue: '70 kg × 10',
                nextExercise: 'Romanian Deadlift',
                nextDetail: '3 sets · 8–12 reps · target RIR 2',
                nextHistory: 'Last time 67.5 kg × 10, 10, 9',
                primaryLabel: 'Skip to set-up',
              ),
            ),
            (
              'Set up',
              floods.setUp,
              0.7,
              _FrameLayout.topBar,
              const SetUpView(
                name: 'Romanian Deadlift',
                plan: '3 sets · 8–12 reps · target RIR 2',
                countdown: '0:48',
                load: '70 kg × 10',
                note: 'Bar at mid-shin, rack pins on 9',
                onAdjust: _noneInt,
                onReady: _none,
              ),
            ),
            (
              'Hold',
              floods.hold,
              0.6,
              _FrameLayout.topBar,
              const HoldView(
                name: 'Plank',
                subtitle: 'Set 2 of 3 · hold',
                elapsed: '0:27',
                targetLine: 'Target 0:45 · best 0:52',
                onStop: _none,
              ),
            ),
            (
              'Finish',
              null,
              0,
              _FrameLayout.own,
              FinishView(
                workoutName: 'Push day A',
                detail: 'Week 4',
                elapsed: const Duration(minutes: 52, seconds: 10),
                sets: 15,
                volumeKg: 8240,
                volumeChangePercent: 4.2,
                newBests: const [
                  FinishBest(
                    exerciseName: 'Bench Press',
                    set: FinishSet(
                      mode: ExerciseTrackingMode.weightedReps,
                      weightKg: 82.5,
                      reps: 8,
                    ),
                  ),
                ],
                exercises: const [
                  FinishExercise(
                    name: 'Bench Press',
                    topSet: FinishSet(
                      mode: ExerciseTrackingMode.weightedReps,
                      weightKg: 82.5,
                      reps: 8,
                    ),
                    change: FinishChange.weight(2.5),
                  ),
                  FinishExercise(
                    name: 'Plank',
                    topSet: FinishSet(
                      mode: ExerciseTrackingMode.timed,
                      durationSeconds: 52,
                    ),
                    change: FinishChange.seconds(7),
                  ),
                ],
                rir: const RirRow(value: null, onSelected: _noneInt),
                onBack: _none,
                onSave: _none,
              ),
            ),
          ];

          return Scaffold(
            backgroundColor: floods.ground.flood,
            body: Column(
              children: [
                ScreenHeader.pushed(
                  title: 'Session stages',
                  meta: 'Wave 2 views · fixed levels',
                  trailing: TextAction(
                    label: 'Plan',
                    large: true,
                    onPressed: () => _openPlan(context),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      AppSpace.xs,
                      AppSpace.gutter,
                      AppSpace.xl,
                    ),
                    children: [
                      for (final (label, flood, level, layout, view) in frames)
                        _PhoneFrame(
                          label: label,
                          flood: flood,
                          level: level,
                          layout: layout,
                          size: _phone,
                          insets: _insets,
                          child: view,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The session's motion (docs/specs/2026-12-05-session-ready-and-motion.md
/// §5), one item per movement, each with a button that plays it again. The
/// page is in the session theme. Under reduced motion every item is a cut.
///
/// To add a movement, add a [SessionMotionItem] to [items].
class SessionMotionPage extends StatelessWidget {
  const SessionMotionPage({super.key});

  /// Every movement that exists so far, in the order of spec §5.
  static final List<SessionMotionItem> items = [
    SessionMotionItem(
      title: 'Digit roll',
      detail: 'Only the changed digits roll: up for more, down for less',
      action: 'Next value',
      builder: (context, run) => _DigitRollDemo(run: run),
    ),
    SessionMotionItem(
      title: 'Count-up',
      detail: 'Finish: time, sets and volume count up once',
      action: 'Count again',
      builder: (context, run) => _CountUpDemo(key: ValueKey(run)),
    ),
    SessionMotionItem(
      title: 'Figure plays once',
      detail: 'A Ready row lands: one rep, then the still',
      action: 'Play again',
      builder: (context, run) => _PlayOnceDemo(key: ValueKey(run)),
    ),
    SessionMotionItem(
      title: 'Start',
      detail:
          'Chalk rises over Ready, the first Lift shows at full, the chalk '
          'drains away',
      builder: (context, run) => _StartRevealDemo(key: ValueKey(run)),
    ),
    SessionMotionItem(
      title: 'Flood rise into Rest',
      detail:
          'The flood rises, then drains linearly; a 6 s rest still ends '
          'at 6 s',
      builder: (context, run) => _FloodRiseDemo(key: ValueKey(run)),
    ),
    SessionMotionItem(
      title: 'View fade',
      detail:
          'A stage change fades the new view in; both flood copies on '
          'one clock',
      action: 'Next stage',
      builder: (context, run) => _ViewFadeDemo(run: run),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppThemeData.session(),
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.background,
          body: Column(
            children: [
              const ScreenHeader.pushed(
                title: 'Session motion',
                meta: 'Spec §5 · tap to play',
              ),
              // Not lazy: every item is built (and plays) when the page opens.
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    AppSpace.xs,
                    AppSpace.gutter,
                    AppSpace.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items) ...[
                        _SessionMotionTile(item: item),
                        const SizedBox(height: AppSpace.cardGap),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One movement on the [SessionMotionPage]: a title, a line on what it is,
/// a demo built for each [run] (0, then +1 per press of the [action]
/// button), and the button.
class SessionMotionItem {
  const SessionMotionItem({
    required this.title,
    required this.detail,
    required this.builder,
    this.action = 'Play',
  });

  final String title;
  final String detail;
  final String action;

  /// Builds the demo for run number `run`. Key it on `run` to restart a
  /// one-shot animation; read `run` to step a demo that reacts to change.
  final Widget Function(BuildContext context, int run) builder;
}

class _SessionMotionTile extends StatefulWidget {
  const _SessionMotionTile({required this.item});

  final SessionMotionItem item;

  @override
  State<_SessionMotionTile> createState() => _SessionMotionTileState();
}

class _SessionMotionTileState extends State<_SessionMotionTile> {
  int _run = 0;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          CardHeader(label: item.title),
          Text(item.detail, style: context.type.meta),
          Center(child: item.builder(context, _run)),
          SecondaryButton(
            label: item.action,
            onPressed: () => setState(() => _run++),
          ),
        ],
      ),
    );
  }
}

/// Steps through weights that roll up and down, carries included.
class _DigitRollDemo extends StatelessWidget {
  const _DigitRollDemo({required this.run});

  final int run;

  static const _values = ['82.5', '85', '87.5', '100', '97.5', '9', '10', '8'];

  @override
  Widget build(BuildContext context) {
    final value = _values[run % _values.length];
    return RollingNumeral(
      value,
      style: context.type.sessionStat.copyWith(color: context.colors.text),
    );
  }
}

/// The Finish numerals counting up from zero.
class _CountUpDemo extends StatelessWidget {
  const _CountUpDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.type.sessionStat.copyWith(color: context.colors.text);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        spacing: AppSpace.xl,
        children: [
          CountUp(
            value: 52 * 60 + 40,
            format: (v) {
              final s = v.round();
              return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
            },
            style: style,
          ),
          CountUp(value: 15, format: (v) => '${v.round()}', style: style),
          CountUp(
            value: 4.9,
            format: (v) => '${v.toStringAsFixed(1)} t',
            style: style,
          ),
        ],
      ),
    );
  }
}

/// Ready's row figures: one rep each, then the still; the first loops.
class _PlayOnceDemo extends StatelessWidget {
  const _PlayOnceDemo({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpace.sm,
      children: [
        MotionFigure(motion: motionForKey('bench_press')!, size: 64),
        for (final key in const ['back_squats', 'pull_ups', 'deadlifts'])
          MotionFigure(motion: motionForKey(key)!, size: 64, plays: 1),
      ],
    );
  }
}

/// The frame the stage demos play in: a small slice of a session screen.
class _StageDemoFrame extends StatelessWidget {
  const _StageDemoFrame({required this.child});

  final Widget child;

  static const Size size = Size(240, 150);

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: SizedBox.fromSize(size: size, child: child),
    );
  }
}

/// A stage's name in the session's numeral style, in the ink of its copy.
class _StageWord extends StatelessWidget {
  const _StageWord(this.word);

  final String word;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        word,
        style: context.type.sessionStat.copyWith(
          color: SessionInk.of(context).text,
        ),
      ),
    );
  }
}

/// Start (motion spec §5): the chalk rises over Ready (`rise`, `weight`),
/// Lift takes its place at full, the chalk drains away (`settle`, `drain`).
class _StartRevealDemo extends StatefulWidget {
  const _StartRevealDemo({super.key});

  @override
  State<_StartRevealDemo> createState() => _StartRevealDemoState();
}

class _StartRevealDemoState extends State<_StartRevealDemo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _chalk = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_chalk.isAnimating || _started) return;
    if (AppMotion.reduced(context)) {
      _started = true;
      return;
    }
    _chalk.animateTo(1, duration: AppMotion.rise, curve: AppMotion.weight).then(
      (_) {
        if (!mounted) return;
        setState(() => _started = true);
        _chalk.animateTo(0, duration: AppMotion.settle, curve: AppMotion.drain);
      },
    );
  }

  @override
  void dispose() {
    _chalk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StageDemoFrame(
      child: Stack(
        fit: StackFit.expand,
        children: [
          StateFlood(
            flood: null,
            level: const AlwaysStoppedAnimation(0),
            child: _StageWord(_started ? 'Lift' : 'Ready'),
          ),
          RevealCurtain(level: _chalk, color: context.floods.setUp.flood),
        ],
      ),
    );
  }
}

/// Done → Rest (motion spec §5): the flood rises from empty to full
/// (`rise`, `weight`), then drains linearly to empty at the rest's end.
class _FloodRiseDemo extends StatefulWidget {
  const _FloodRiseDemo({super.key});

  @override
  State<_FloodRiseDemo> createState() => _FloodRiseDemoState();
}

class _FloodRiseDemoState extends State<_FloodRiseDemo>
    with SingleTickerProviderStateMixin {
  static const _rest = Duration(seconds: 6);

  late final AnimationController _level = AnimationController(vsync: this);
  bool _playing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playing) return;
    _playing = true;
    final rise = AppMotion.of(context, AppMotion.rise);
    if (rise == Duration.zero) {
      _level.value = 1;
      _level.animateTo(0, duration: _rest, curve: Curves.linear);
    } else {
      _level.animateWith(
        RiseThenDrain(from: 0, peak: 1, rise: rise, total: _rest),
      );
    }
  }

  @override
  void dispose() {
    _level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StageDemoFrame(
      child: StateFlood(
        flood: context.floods.rest,
        level: _level,
        child: const _StageWord('Rest'),
      ),
    );
  }
}

/// A stage change (motion spec §5): the new view fades in (`quick`). Both
/// copies under the flood read the one controller, so the seam at the level
/// never shows.
class _ViewFadeDemo extends StatefulWidget {
  const _ViewFadeDemo({required this.run});

  final int run;

  @override
  State<_ViewFadeDemo> createState() => _ViewFadeDemoState();
}

class _ViewFadeDemoState extends State<_ViewFadeDemo>
    with SingleTickerProviderStateMixin {
  static const _stages = ['Lift', 'Rest', 'Set up', 'Hold'];

  late final AnimationController _fade = AnimationController(
    vsync: this,
    value: 1,
    duration: AppMotion.quick,
  );

  @override
  void didUpdateWidget(_ViewFadeDemo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.run == widget.run) return;
    if (AppMotion.reduced(context)) {
      _fade.value = 1;
    } else {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StageDemoFrame(
      child: StateFlood(
        flood: context.floods.rest,
        level: const AlwaysStoppedAnimation(0.5),
        child: FadeTransition(
          opacity: _fade,
          child: _StageWord(_stages[widget.run % _stages.length]),
        ),
      ),
    );
  }
}

/// One stage at phone size, scaled to the gallery's width: the flood, the
/// top bar when the view takes one, and the view inside the stage margins.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({
    required this.label,
    required this.flood,
    required this.level,
    required this.layout,
    required this.size,
    required this.insets,
    required this.child,
  });

  final String label;
  final FloodColors? flood;
  final double level;

  final _FrameLayout layout;
  final Size size;
  final EdgeInsets insets;
  final Widget child;

  /// The stage views' side margin (the designs' 20 px).
  static const double _margin = HoldView.sideMargin;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    Widget stage = child;
    if (layout != _FrameLayout.own) {
      const bar = SessionTopBar(
        segments: [1, 1, 0.66, 0, 0],
        title: 'Push day A · exercise 3 of 5',
        elapsed: '27:20',
        onOpenPlan: null,
      );
      final margins = layout == _FrameLayout.margins;
      stage = Padding(
        padding: insets,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: _margin),
              child: bar,
            ),
            const SizedBox(height: AppSpace.lg),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  margins ? _margin : 0,
                  0,
                  margins ? _margin : 0,
                  margins ? AppSpace.lg : 0,
                ),
                child: child,
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.sm,
        children: [
          Text(label, style: t.meta.copyWith(color: c.textMuted)),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: AspectRatio(
              aspectRatio: size.width / size.height,
              child: FittedBox(
                child: SizedBox.fromSize(
                  size: size,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      size: size,
                      padding: insets,
                      viewPadding: insets,
                    ),
                    child: StateFlood(
                      flood: flood,
                      level: AlwaysStoppedAnimation(level),
                      child: stage,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How a stage frame places its view: under the top bar inside the stage
/// margins (Lift, Rest), under the top bar with its own margins (Set up,
/// Hold), or on its own (Finish).
enum _FrameLayout { margins, topBar, own }

/// A full screen [LargeTitleScrollView] with filler cards, opened from the
/// gallery (a nested scroll view inside the gallery list would fight it).
class _LargeTitleDemo extends StatelessWidget {
  const _LargeTitleDemo();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LargeTitleScrollView(
        title: 'Today',
        leading: IconAction(
          icon: Icons.chevron_left_rounded,
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            sliver: SliverList.list(
              children: [
                AppCard.hero(
                  child: MorphingAction(
                    label: 'Start workout',
                    compactLabel: 'Start',
                    barTitle: 'Pull Day A',
                    onPressed: () {},
                    child: PrimaryButton(
                      label: 'Start workout',
                      onPressed: () {},
                    ),
                  ),
                ),
                for (var i = 1; i <= 12; i++) ...[
                  const SizedBox(height: AppSpace.cardGap),
                  AppCard(child: Text('Card $i', style: context.type.body)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
