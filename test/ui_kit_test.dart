// Widget tests for the UI rework kit (lib/widgets/ui/). Every component is
// pumped in the dark and the light theme and its callbacks are exercised.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/debug/ui_gallery_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

ThemeData _theme(String name) =>
    name == 'dark' ? AppThemeData.dark() : AppThemeData.light();

Widget _host(ThemeData theme, Widget child) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  ),
);

void main() {
  for (final name in ['dark', 'light']) {
    group('$name theme', () {
      testWidgets('tokens are reachable from a BuildContext', (tester) async {
        final theme = _theme(name);
        late AppColors colors;
        late AppTypography type;
        await tester.pumpWidget(
          _host(
            theme,
            Builder(
              builder: (context) {
                colors = context.colors;
                type = context.type;
                return const SizedBox();
              },
            ),
          ),
        );
        expect(colors.text, isNot(colors.background));
        expect(type.display.fontSize, 28);
        expect(type.display.fontWeight, FontWeight.w800);
        expect(type.title.fontSize, 20);
        expect(type.headline.fontSize, 17);
        expect(type.body.fontSize, 15);
        expect(type.meta.fontSize, 13);
        expect(type.meta.color, colors.textMuted);
        expect(type.eyebrow.fontSize, 11);
        expect(type.stat.fontSize, 28);
        expect(type.statSmall.fontSize, 20);
        expect(type.button.fontWeight, FontWeight.w700);
        expect(
          type.stat.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        if (name == 'dark') {
          expect(colors.background, const Color(0xFF181C21));
          expect(colors.surface, const Color(0xFF2F3237));
          expect(colors.surfaceHigh, const Color(0xFF3D4045));
          expect(colors.text, const Color(0xFFEEEEF1));
          expect(colors.textMuted, const Color(0xFFB2B3BA));
          expect(colors.textFaint, const Color(0xFF6F7077));
          expect(theme.scaffoldBackgroundColor, colors.background);
        }
      });

      testWidgets('AppCard, hero and rows', (tester) async {
        final theme = _theme(name);
        var taps = 0;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                AppCard(
                  onTap: () => taps++,
                  child: const Text('Volume this week'),
                ),
                const AppCard.hero(child: Text('Pull Day A')),
                AppCard.rows(
                  children: [
                    ListRow(
                      title: 'Programs',
                      icon: Icons.fitness_center,
                      onTap: () => taps++,
                    ),
                    const ListRow(title: 'Exercises', value: '181'),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.tap(find.text('Volume this week'));
        await tester.tap(find.text('Programs'));
        expect(taps, 2);
        expect(find.byType(Divider), findsOneWidget);
        expect(find.text('181'), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      });

      testWidgets('ListRow long press runs its own action', (tester) async {
        final theme = _theme(name);
        var taps = 0;
        var longPresses = 0;
        await tester.pumpWidget(
          _host(
            theme,
            ListRow(
              title: 'Bench Press',
              value: '62.5 kg',
              onTap: () => taps++,
              onLongPress: () => longPresses++,
            ),
          ),
        );
        await tester.tap(find.text('Bench Press'));
        await tester.longPress(find.text('Bench Press'));
        expect(taps, 1);
        expect(longPresses, 1);
      });

      testWidgets('ListRow destructive and StatBlock verdict colours', (
        tester,
      ) async {
        final theme = _theme(name);
        final c = theme.extension<AppColors>()!;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                ListRow(
                  icon: Icons.delete_outline_rounded,
                  title: 'Clear history',
                  destructive: true,
                  onTap: () {},
                ),
                StatBlock(
                  label: 'BMI',
                  value: '23.9',
                  caption: 'Normal weight',
                  captionColor: c.success,
                ),
                const StatBlock(value: '1980', caption: 'To lose weight'),
              ],
            ),
          ),
        );
        expect(
          tester.widget<Text>(find.text('Clear history')).style?.color,
          c.danger,
        );
        expect(
          tester.widget<Text>(find.text('Normal weight')).style?.color,
          c.success,
        );
        expect(
          tester.widget<Text>(find.text('To lose weight')).style?.color,
          c.textMuted,
        );
      });

      testWidgets('WheelPicker reports the item under its band', (
        tester,
      ) async {
        final theme = _theme(name);
        int? kg;
        int? half;
        await tester.pumpWidget(
          _host(
            theme,
            WheelPicker(
              unit: 'kg',
              separators: const ['.'],
              columns: [
                WheelColumn(
                  itemCount: 271,
                  label: (i) => '${i + 30}',
                  initialIndex: 39,
                  onChanged: (i) => kg = i + 30,
                ),
                WheelColumn(
                  itemCount: 2,
                  width: 56,
                  label: (i) => i == 1 ? '5' : '0',
                  initialIndex: 0,
                  onChanged: (i) => half = i,
                ),
              ],
            ),
          ),
        );
        expect(find.text('69'), findsOneWidget);
        expect(find.text('kg'), findsOneWidget);
        expect(find.text('.'), findsOneWidget);
        expect(tester.getSize(find.byType(WheelPicker)).height, 220);
        await tester.drag(
          find.byType(ListWheelScrollView).first,
          const Offset(0, -44),
        );
        await tester.pumpAndSettle();
        expect(kg, 70);
        await tester.drag(
          find.byType(ListWheelScrollView).last,
          const Offset(0, -44),
        );
        await tester.pumpAndSettle();
        expect(half, 1);
      });

      testWidgets('WheelPicker: selected row in text, others textFaint', (
        tester,
      ) async {
        final theme = _theme(name);
        final c = theme.extension<AppColors>()!;
        await tester.pumpWidget(
          _host(
            theme,
            WheelPicker(
              columns: [
                WheelColumn(
                  itemCount: 10,
                  label: (i) => 'n$i',
                  initialIndex: 4,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        );
        Color colorOf(String s) =>
            tester.widget<Text>(find.text(s)).style!.color!;
        expect(colorOf('n4'), c.text);
        expect(colorOf('n3'), c.textFaint);
        expect(colorOf('n5'), c.textFaint);
        expect(
          tester.widget<Text>(find.text('n4')).style!.fontWeight,
          FontWeight.w700,
        );
        await tester.drag(
          find.byType(ListWheelScrollView),
          const Offset(0, -44),
        );
        await tester.pumpAndSettle();
        expect(colorOf('n5'), c.text);
        expect(colorOf('n4'), c.textFaint);
      });

      testWidgets('a looping WheelColumn wraps both ways', (tester) async {
        final theme = _theme(name);
        int? minute;
        await tester.pumpWidget(
          _host(
            theme,
            WheelPicker(
              separators: const [':'],
              columns: [
                WheelColumn(
                  itemCount: 24,
                  looping: true,
                  label: (i) => 'h$i',
                  initialIndex: 0,
                  onChanged: (_) {},
                ),
                WheelColumn(
                  itemCount: 60,
                  looping: true,
                  label: (i) => 'm$i',
                  initialIndex: 59,
                  onChanged: (i) => minute = i,
                ),
              ],
            ),
          ),
        );
        // Above 0 on the hours drum sits 23.
        expect(find.text('h23'), findsOneWidget);
        expect(find.text('m0'), findsOneWidget);
        await tester.drag(
          find.byType(ListWheelScrollView).last,
          const Offset(0, -44),
        );
        await tester.pumpAndSettle();
        expect(minute, 0);
        await tester.drag(
          find.byType(ListWheelScrollView).last,
          const Offset(0, 88),
        );
        await tester.pumpAndSettle();
        expect(minute, 58);
      });

      testWidgets('CardHeader with value, delta, badge and action', (
        tester,
      ) async {
        final theme = _theme(name);
        var switched = false;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                const CardHeader(label: 'Supplements', value: '2 / 3'),
                const CardHeader(
                  label: 'Volume this week',
                  trailing: Delta.up('6.2%'),
                ),
                const CardHeader(
                  label: 'PRs this week',
                  trailing: StatusBadge.pr(label: '5'),
                ),
                CardHeader(
                  label: 'Next workout',
                  eyebrow: true,
                  trailing: TextAction(
                    label: 'Switch',
                    onPressed: () => switched = true,
                  ),
                ),
                const GroupLabel('Training'),
              ],
            ),
          ),
        );
        expect(find.text('2 / 3'), findsOneWidget);
        expect(find.text('▲ 6.2%'), findsOneWidget);
        expect(find.text('NEXT WORKOUT'), findsOneWidget);
        expect(find.text('TRAINING'), findsOneWidget);
        expect(find.byIcon(Icons.star_rounded), findsOneWidget);
        await tester.tap(find.text('Switch'));
        expect(switched, isTrue);
        // A header action is dense so the header keeps one line.
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text('Switch'),
                  matching: find.byType(InkWell),
                ),
              )
              .height,
          32,
        );
      });

      testWidgets('buttons fire and respect disabled', (tester) async {
        final theme = _theme(name);
        final pressed = <String>[];
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                PrimaryButton(
                  label: 'Start workout',
                  onPressed: () => pressed.add('primary'),
                ),
                PrimaryButton(
                  label: 'Finish',
                  icon: Icons.check,
                  onPressed: () => pressed.add('icon'),
                ),
                const PrimaryButton(label: 'Save goal', onPressed: null),
                SecondaryButton(
                  label: 'Add set',
                  onPressed: () => pressed.add('secondary'),
                ),
                SecondaryButton.destructive(
                  label: 'Delete session',
                  onPressed: () => pressed.add('delete'),
                ),
                TextAction(
                  label: 'Show all 5',
                  onPressed: () => pressed.add('text'),
                ),
                IconAction(
                  icon: Icons.person,
                  tooltip: 'Profile',
                  onPressed: () => pressed.add('iconAction'),
                ),
              ],
            ),
          ),
        );
        for (final l in [
          'Start workout',
          'Finish',
          'Save goal',
          'Add set',
          'Delete session',
          'Show all 5',
        ]) {
          await tester.tap(find.text(l));
        }
        await tester.tap(find.byTooltip('Profile'));
        expect(pressed, [
          'primary',
          'icon',
          'secondary',
          'delete',
          'text',
          'iconAction',
        ]);
        expect(
          tester
              .getSize(find.widgetWithText(FilledButton, 'Start workout'))
              .height,
          48,
        );
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text('Show all 5'),
                  matching: find.byType(InkWell),
                ),
              )
              .height,
          44,
        );
      });

      testWidgets('ValueField, DoneToggle and IconTile', (tester) async {
        final theme = _theme(name);
        var tapped = 0;
        bool? done;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                ValueField(
                  value: '80',
                  unit: 'kg',
                  focused: true,
                  onTap: () => tapped++,
                ),
                const ValueField(value: '', unit: 'reps'),
                DoneToggle(value: false, onChanged: (v) => done = v),
                const IconTile(icon: Icons.bolt, active: true),
                const IconTile(icon: Icons.person, circle: true),
              ],
            ),
          ),
        );
        expect(find.text('80 kg'), findsOneWidget);
        expect(find.text('–'), findsOneWidget);
        await tester.tap(find.text('80 kg'));
        expect(tapped, 1);
        await tester.tap(find.byType(DoneToggle));
        expect(done, isTrue);
        expect(tester.getSize(find.byType(DoneToggle)), const Size(36, 36));
      });

      testWidgets('DateTile shows day over weekday in the IconTile shape', (
        tester,
      ) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                DateTile(date: DateTime(2026, 12, 1), active: true),
                DateTile(date: DateTime(2026, 11, 29)),
              ],
            ),
          ),
        );
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Tue'), findsOneWidget);
        expect(find.text('29'), findsOneWidget);
        expect(find.text('Sun'), findsOneWidget);
        expect(tester.getSize(find.byType(DateTile).first), const Size(36, 36));
        final c = theme.extension<AppColors>()!;
        expect(tester.widget<Text>(find.text('1')).style!.color, c.accent);
        expect(tester.widget<Text>(find.text('Sun')).style!.color, c.textMuted);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ValueField stepper and dim, large DoneToggle, bare '
          'IconAction', (tester) async {
        final theme = _theme(name);
        var reps = 8;
        var tapped = 0;
        var more = 0;
        await tester.pumpWidget(
          _host(
            theme,
            StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  ValueField(
                    value: '$reps',
                    unit: 'reps',
                    onTap: () => tapped++,
                    onDecrement: () => setState(() => reps--),
                    onIncrement: () => setState(() => reps++),
                  ),
                  const ValueField(value: '80', unit: 'kg', dim: true),
                  DoneToggle(value: true, onChanged: (_) {}, size: 44),
                  IconAction.bare(
                    icon: Icons.more_horiz,
                    tooltip: 'More',
                    onPressed: () => more++,
                  ),
                ],
              ),
            ),
          ),
        );
        final colors = tester.element(find.byType(Column).first).colors;
        await tester.tap(find.byIcon(Icons.add_rounded));
        await tester.pump();
        expect(find.text('9 reps'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.remove_rounded));
        await tester.tap(find.byIcon(Icons.remove_rounded));
        await tester.pump();
        expect(find.text('7 reps'), findsOneWidget);
        await tester.tap(find.text('7 reps'));
        expect(tapped, 1);
        expect(tester.getSize(find.byType(ValueField).first).height, 44);
        expect(
          tester.widget<Text>(find.text('80 kg')).style?.color,
          colors.textMuted,
        );
        expect(tester.getSize(find.byType(DoneToggle)), const Size(44, 44));
        await tester.tap(find.byTooltip('More'));
        expect(more, 1);
        final bare = tester.widget<Material>(
          find.descendant(
            of: find.byType(IconAction),
            matching: find.byType(Material),
          ),
        );
        expect(bare.color, Colors.transparent);
      });

      testWidgets('LabeledField and GroupLabel.inCard', (tester) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(
            theme,
            const Column(
              children: [
                LabeledField(
                  label: 'Coaching note',
                  hint: 'optional',
                  child: ValueField(value: '3', unit: 'sets'),
                ),
                GroupLabel.inCard('Finisher', trailing: Text('3 rounds')),
              ],
            ),
          ),
        );
        final c = theme.extension<AppColors>()!;
        expect(find.text('Coaching note · optional'), findsOneWidget);
        expect(find.text('3 sets'), findsOneWidget);
        expect(find.text('FINISHER'), findsOneWidget);
        expect(find.text('3 rounds'), findsOneWidget);
        // The label sits flush with the content (no 4 side inset).
        expect(
          tester.getTopLeft(find.text('FINISHER')).dx,
          tester.getTopLeft(find.byType(GroupLabel)).dx,
        );
        final label = tester.widget<RichText>(
          find
              .descendant(
                of: find.byType(LabeledField),
                matching: find.byType(RichText),
              )
              .first,
        );
        TextStyle? hintStyle;
        label.text.visitChildren((span) {
          if (span is TextSpan && span.text == ' · optional') {
            hintStyle = span.style;
          }
          return true;
        });
        expect(hintStyle?.color, c.textFaint);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Delta.of picks direction and formats', (tester) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                Delta.of(2.5, suffix: ' kg'),
                Delta.of(-3, suffix: '%'),
                Delta.of(0, suffix: ' kg'),
                const StatusBadge(label: 'Done', tone: BadgeTone.success),
                const StatusBadge(label: 'Missed', tone: BadgeTone.danger),
              ],
            ),
          ),
        );
        expect(find.text('▲ 2.5 kg'), findsOneWidget);
        expect(find.text('▼ 3%'), findsOneWidget);
        expect(find.text('0 kg'), findsOneWidget);
      });

      testWidgets('Delta colours follow higherIsBetter', (tester) async {
        final theme = _theme(name);
        final c = theme.extension<AppColors>()!;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                Delta.of(-0.4, suffix: ' kg', higherIsBetter: false),
                Delta.of(0.3, suffix: ' kg', higherIsBetter: false),
                Delta.of(0.2, suffix: ' kg', higherIsBetter: null),
                Delta.of(-0.04, suffix: ' kg'),
                const Delta.up('6.2%'),
                const Delta.down('3%'),
              ],
            ),
          ),
        );
        Color? colorOf(String text) =>
            tester.widget<Text>(find.text(text)).style?.color;
        expect(colorOf('▼ 0.4 kg'), c.success);
        expect(colorOf('▲ 0.3 kg'), c.danger);
        expect(colorOf('▲ 0.2 kg'), c.textMuted);
        // A change that rounds to zero is no change: no arrow, muted.
        expect(colorOf('0 kg'), c.textMuted);
        expect(colorOf('▲ 6.2%'), c.success);
        expect(colorOf('▼ 3%'), c.danger);
      });

      testWidgets('AppChartStyle guide line is dashed and muted', (
        tester,
      ) async {
        final theme = _theme(name);
        late AppChartStyle style;
        await tester.pumpWidget(
          _host(
            theme,
            Builder(
              builder: (context) {
                style = AppChartStyle.of(context);
                return const SizedBox();
              },
            ),
          ),
        );
        final guide = style.guideLine(const [FlSpot(0, 1), FlSpot(1, 2)]);
        expect(guide.color, style.colors.textMuted);
        expect(guide.dashArray, isNotNull);
        expect(guide.isCurved, isFalse);
        expect(guide.dotData.show, isFalse);
        expect(guide.belowBarData.show, isFalse);
      });

      testWidgets('Segmented and Choice report selection', (tester) async {
        final theme = _theme(name);
        String? segment;
        bool? chest;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                Segmented<String>(
                  options: const [
                    SegmentOption('volume', 'Volume'),
                    SegmentOption('strength', 'Strength'),
                  ],
                  selected: 'volume',
                  onChanged: (v) => segment = v,
                ),
                Choice(
                  label: 'Chest',
                  selected: false,
                  onSelected: (v) => chest = v,
                ),
                const Choice(label: 'Back', selected: true, onSelected: null),
              ],
            ),
          ),
        );
        await tester.tap(find.text('Volume'));
        expect(
          segment,
          isNull,
          reason: 'tapping the selected segment is a no-op',
        );
        await tester.tap(find.text('Strength'));
        expect(segment, 'strength');
        await tester.tap(find.text('Chest'));
        expect(chest, isTrue);
        await tester.tap(find.text('Back')); // disabled: no throw, no callback
        expect(tester.getSize(find.byType(Segmented<String>)).height, 40);
      });

      testWidgets('a soft Choice fills with wash(accent) and accent text', (
        tester,
      ) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                Choice(label: 'Chest', selected: true, onSelected: (_) {}),
                Choice(
                  label: 'Triceps',
                  selected: true,
                  soft: true,
                  onSelected: (_) {},
                ),
                Choice(
                  label: 'Abs',
                  selected: false,
                  soft: true,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        final c = theme.extension<AppColors>()!;
        Color fillOf(String label) {
          final box = tester.widget<AnimatedContainer>(
            find.ancestor(
              of: find.text(label),
              matching: find.byType(AnimatedContainer),
            ),
          );
          return (box.decoration! as BoxDecoration).color!;
        }

        Color textOf(String label) =>
            tester.widget<Text>(find.text(label)).style!.color!;

        expect(fillOf('Chest'), c.cta);
        expect(textOf('Chest'), c.onCta);
        expect(fillOf('Triceps'), c.wash(c.accent));
        expect(textOf('Triceps'), c.accent);
        expect(fillOf('Abs'), c.surfaceHigh, reason: 'soft only when selected');
        expect(textOf('Abs'), c.text);
      });

      testWidgets('a fill Choice takes its width and centres the label', (
        tester,
      ) async {
        final theme = _theme(name);
        var tapped = false;
        await tester.pumpWidget(
          _host(
            theme,
            Row(
              children: [
                for (final d in ['M', 'T', 'W'])
                  Expanded(
                    child: Choice(
                      label: d,
                      fill: true,
                      selected: d == 'M',
                      onSelected: (_) => tapped = true,
                    ),
                  ),
              ],
            ),
          ),
        );
        final box = tester.getRect(
          find.ancestor(of: find.text('W'), matching: find.byType(Choice)),
        );
        final label = tester.getRect(find.text('W'));
        expect(box.width, greaterThan(label.width * 3));
        expect((box.center.dx - label.center.dx).abs(), lessThan(1));
        await tester.tap(find.text('T'));
        expect(tapped, isTrue);
      });

      testWidgets('ProgressBar, StatBlock, RingTimer, charts', (tester) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(
            theme,
            const Column(
              children: [
                ProgressBar(value: 0.5),
                ProgressBar.complete(value: 2), // clamped
                StatBlock(
                  label: 'Volume this week',
                  value: '18.4',
                  unit: 't',
                  caption: '4 sessions',
                ),
                RingTimer(progress: 0.6, label: '1:12'),
                MiniBars(values: [6, 7, null, 5]),
                Sparkline(values: [80, 81, 79.5, 82]),
                Sparkline(values: [80, 81, 79.5], guide: [80, 80.5, 81]),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1:12'), findsOneWidget);
        expect(find.text('Volume this week'), findsOneWidget);
        expect(find.text('4 sessions'), findsOneWidget);
        expect(tester.getSize(find.byType(ProgressBar).first).height, 6);
      });

      testWidgets('RangeBar places its band and dot, colours a flag', (
        tester,
      ) async {
        final theme = _theme(name);
        late AppColors colors;
        await tester.pumpWidget(
          _host(
            theme,
            Builder(
              builder: (context) {
                colors = context.colors;
                return SizedBox(
                  width: 300,
                  child: Column(
                    children: [
                      const RangeBar(
                        key: ValueKey('plain'),
                        value: 6,
                        low: 4,
                        high: 20,
                        max: 26,
                        labels: ('Low', 'Good', 'High'),
                      ),
                      RangeBar(
                        key: const ValueKey('flag'),
                        value: 40, // beyond max: clamped to the end
                        low: 3,
                        high: 16,
                        max: 21,
                        color: colors.danger,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
        expect(find.text('Low'), findsOneWidget);
        expect(find.text('Good'), findsOneWidget);
        expect(find.text('High'), findsOneWidget);

        Iterable<BoxDecoration> dots(String key) => tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((d) => d.decoration as BoxDecoration)
            .where((d) => d.shape == BoxShape.circle);
        expect(dots('plain').single.color, colors.accent);
        expect(dots('flag').single.color, colors.danger);
        expect(colors.volumeRamp, hasLength(3));
        expect(colors.volumeRamp.toSet(), hasLength(3));
        expect(colors.volumeRamp.last, colors.accent);
      });

      testWidgets('AppChartStyle line tooltips use the kit colours', (
        tester,
      ) async {
        final theme = _theme(name);
        late AppChartStyle style;
        await tester.pumpWidget(
          _host(
            theme,
            Builder(
              builder: (context) {
                style = AppChartStyle.of(context);
                return const SizedBox();
              },
            ),
          ),
        );
        final touch = style.lineTouch((s) => '${s.y} kg');
        expect(touch.enabled, isTrue);
        expect(
          touch.touchTooltipData.getTooltipColor(
            LineBarSpot(
              style.line(const [FlSpot(0, 1)]),
              0,
              const FlSpot(0, 1),
            ),
          ),
          style.colors.surfaceHigh,
        );
        expect(style.tooltipText.color, style.colors.text);
        expect(style.noLineTouch.enabled, isFalse);
      });

      testWidgets('ScreenHeader root and pushed', (tester) async {
        final theme = _theme(name);
        var finished = false;
        var back = false;
        await tester.pumpWidget(
          _host(
            theme,
            Column(
              children: [
                ScreenHeader(
                  meta: 'Thursday, 3 December',
                  title: 'Today',
                  trailing: IconAction(
                    icon: Icons.person,
                    tooltip: 'Profile',
                    onPressed: () {},
                  ),
                ),
                ScreenHeader.pushed(
                  title: 'Pull Day A',
                  meta: 'Week 4 · 24:10',
                  onBack: () => back = true,
                  trailing: TextAction(
                    label: 'Finish',
                    large: true,
                    onPressed: () => finished = true,
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.tap(find.byTooltip('Back'));
        await tester.tap(find.text('Finish'));
        expect(back, isTrue);
        expect(finished, isTrue);
        expect(find.text('Today'), findsOneWidget);
      });

      testWidgets('AppTabBar selects', (tester) async {
        final theme = _theme(name);
        int? selected;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              extendBody: true,
              body: const SizedBox(),
              bottomNavigationBar: AppTabBar(
                items: const [
                  AppTabItem('Today'),
                  AppTabItem('Progress'),
                  AppTabItem('Hub'),
                ],
                selectedIndex: 0,
                onSelected: (i) => selected = i,
              ),
            ),
          ),
        );
        // Labels are drawn in caps, as in Hue.
        await tester.tap(find.text('HUB'));
        expect(selected, 2);
      });

      testWidgets('showAppSheet returns the primary result', (tester) async {
        final theme = _theme(name);
        String? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      result = await showAppSheet<String>(
                        context,
                        builder: (ctx) => AppSheet(
                          title: 'Log weigh-in',
                          primary: PrimaryButton(
                            label: 'Save',
                            onPressed: () => Navigator.pop(ctx, 'saved'),
                          ),
                          child: const Text('Last: 82.0 kg'),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Log weigh-in'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(result, 'saved');
      });

      testWidgets('AppSheet subtitle and scrollable list body', (tester) async {
        final theme = _theme(name);
        String? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      result = await showAppSheet<String>(
                        context,
                        builder: (ctx) => AppSheet(
                          title: 'Add exercise',
                          subtitle: 'Pull Day A',
                          scrollableChild: true,
                          child: Column(
                            children: [
                              const TextField(),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: 200,
                                  itemBuilder: (_, i) => ListRow(
                                    title: 'Exercise $i',
                                    onTap: () => Navigator.pop(ctx, '$i'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Pull Day A'), findsOneWidget);
        // Lazy: the far end of the list is not built.
        expect(find.text('Exercise 199'), findsNothing);
        await tester.tap(find.text('Exercise 2'));
        await tester.pumpAndSettle();
        expect(result, '2');
        expect(tester.takeException(), isNull);
      });

      testWidgets('showAppConfirm returns the choice', (tester) async {
        final theme = _theme(name);
        final results = <bool?>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async => results.add(
                      await showAppConfirm(
                        context,
                        title: 'Delete note?',
                        message: 'This note will be removed.',
                        confirmLabel: 'Delete',
                        destructive: true,
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        final colors = theme.extension<AppColors>()!;
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Delete note?'), findsOneWidget);
        final delete = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Delete'),
        );
        expect(
          delete.style!.foregroundColor!.resolve({}),
          colors.danger,
          reason: 'the destructive option is red',
        );
        expect(find.byType(FilledButton), findsNothing);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(results, [true, false]);
      });

      testWidgets('RingTimer.large uses the stat style', (tester) async {
        final theme = _theme(name);
        await tester.pumpWidget(
          _host(theme, const RingTimer.large(progress: 0.5, label: '3')),
        );
        final text = tester.widget<Text>(find.text('3'));
        expect(text.style!.fontSize, 28);
        expect(tester.getSize(find.byType(RingTimer)).width, 144);
      });

      testWidgets('CounterField steps, edits and disables a null step', (
        tester,
      ) async {
        final theme = _theme(name);
        final ctrl = TextEditingController(text: '1');
        addTearDown(ctrl.dispose);
        var plus = 0;
        String? typed;
        await tester.pumpWidget(
          _host(
            theme,
            CounterField(
              controller: ctrl,
              unit: 'reps',
              onIncrement: () => plus++,
              onChanged: (v) => typed = v,
            ),
          ),
        );
        // The number is the stat style, in a 64-high inset.
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.style!.fontSize, 28);
        expect(tester.getSize(find.byType(TextField)).height, 64);
        // Both steps show; the null minus is disabled.
        await tester.tap(find.byIcon(Icons.remove_rounded));
        await tester.tap(find.byIcon(Icons.add_rounded));
        expect(plus, 1);
        final minus = tester.widget<Icon>(find.byIcon(Icons.remove_rounded));
        final colors = theme.extension<AppColors>()!;
        expect(minus.color, colors.textFaint);
        await tester.enterText(find.byType(TextField), '14');
        expect(typed, '14');
        expect(ctrl.text, '14');
        expect(find.text('reps'), findsOneWidget);
      });

      testWidgets('CounterField without steps is just the field', (
        tester,
      ) async {
        final theme = _theme(name);
        final ctrl = TextEditingController(text: '80');
        addTearDown(ctrl.dispose);
        await tester.pumpWidget(
          _host(
            theme,
            CounterField(controller: ctrl, unit: 'kg', decimal: true),
          ),
        );
        expect(find.byIcon(Icons.add_rounded), findsNothing);
        expect(find.text('80'), findsOneWidget);
      });

      testWidgets('EmptyState.inline lays out on one row', (tester) async {
        final theme = _theme(name);
        var tapped = false;
        await tester.pumpWidget(
          _host(
            theme,
            EmptyState.inline(
              icon: Icons.flag_outlined,
              title: 'Set your weight goal',
              message: 'Get a calorie target and coaching',
              action: TextAction(
                label: 'Set goal',
                onPressed: () => tapped = true,
              ),
            ),
          ),
        );
        final title = tester.getTopLeft(find.text('Set your weight goal'));
        final action = tester.getTopLeft(find.text('Set goal'));
        expect(action.dx, greaterThan(title.dx));
        expect((action.dy - title.dy).abs(), lessThan(24));
        await tester.tap(find.text('Set goal'));
        expect(tapped, isTrue);
      });

      testWidgets('EmptyState shows its action', (tester) async {
        final theme = _theme(name);
        var started = false;
        await tester.pumpWidget(
          _host(
            theme,
            EmptyState(
              icon: Icons.history,
              title: 'No sessions yet',
              message: 'Finish a workout to see it here.',
              action: TextAction(
                label: 'Start a workout',
                onPressed: () => started = true,
              ),
            ),
          ),
        );
        await tester.tap(find.text('Start a workout'));
        expect(started, isTrue);
      });

      testWidgets(
        'gallery renders every section and previews the other theme',
        (tester) async {
          final theme = _theme(name);
          tester.view.physicalSize = const Size(1080, 1920);
          tester.view.devicePixelRatio = 2.625;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(theme: theme, home: const UiGalleryScreen()),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Component gallery'), findsOneWidget);
          final list = find.byType(Scrollable).first;
          for (final label in [
            'TODAY CARDS',
            'DURING A WORKOUT',
            'HUB ROWS',
            'BUTTONS',
            'CHOICES',
            'EMPTY STATE',
            'SHEETS AND STOCK WIDGETS',
          ]) {
            await tester.scrollUntilVisible(
              find.text(label),
              400,
              scrollable: list,
            );
            expect(find.text(label), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(name == 'dark' ? 'Light' : 'Dark'));
          // The stock spinner sample animates forever: pump, don't settle.
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            find.text('UI kit · ${name == 'dark' ? 'light' : 'dark'}'),
            findsOneWidget,
          );
        },
      );
    });
  }
}
