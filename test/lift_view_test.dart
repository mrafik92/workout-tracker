import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/circuit_strip.dart';
import 'package:workout_tracker/screens/log/widgets/lift_view.dart';
import 'package:workout_tracker/screens/log/widgets/session_top_bar.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

const _screens = [Size(390, 844), Size(360, 640)];

/// Records every callback the views fire.
class _Log {
  final steps = <(LiftField, int)>[];
  final taps = <LiftField>[];
  final chips = <int>[];
  var done = 0;
  var plan = 0;
}

Future<void> _pump(
  WidgetTester tester,
  Size screen,
  Widget topBar,
  Widget view, {
  FloodColors? flood,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppThemeData.session(),
      home: Scaffold(
        body: StateFlood(
          flood: flood,
          level: const AlwaysStoppedAnimation(0.5),
          child: Padding(
            // The stage margins from lift.html.
            padding: const EdgeInsets.fromLTRB(20, 56, 20, 34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                topBar,
                const SizedBox(height: 16),
                Expanded(child: view),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

SessionTopBar _topBar(
  _Log log, {
  String title = 'Push day A · exercise 2 of 5',
}) => SessionTopBar(
  segments: const [1, 0.66, 0, 0, 0],
  title: title,
  elapsed: '27:20',
  segmentsSemantics: 'Exercise 2 of 5',
  onOpenPlan: () => log.plan++,
);

LiftView _weighted(_Log log, {Set<LiftField> minimum = const {}}) => LiftView(
  figure: const ColoredBox(color: Color(0x00000000)),
  title: 'Bench Press',
  subtitle: 'Set 3 of 3 · target RIR 2',
  mode: LiftMode.weighted,
  weight: '82.5',
  reps: '8',
  minimumFields: minimum,
  historyLine: 'Last time 80 kg × 8 · RIR 2',
  adviceLine: 'Add weight · 2.5 kg up on last time',
  sets: const [
    LiftSetChip(label: 'Set 1', value: '82.5 × 8', state: LiftSetState.done),
    LiftSetChip(label: 'Set 2', value: '82.5 × 7', state: LiftSetState.done),
    LiftSetChip(label: 'Set 3', state: LiftSetState.current),
  ],
  doneSubLabel: 'Log 82.5 kg × 8',
  onStep: (f, d) => log.steps.add((f, d)),
  onTapValue: log.taps.add,
  onChipTap: log.chips.add,
  onDone: () => log.done++,
);

LiftView _bodyweight(_Log log, {Widget? strip}) => LiftView(
  figure: const SizedBox.expand(),
  title: 'Dips',
  subtitle: 'Bodyweight · target RIR 2',
  mode: LiftMode.bodyweight,
  reps: '11',
  historyLine: 'Round 1 today 12 · last time 12, 10, 9',
  adviceLine: 'Add reps · 1 up on last time',
  circuitStrip: strip,
  sets: strip != null
      ? const []
      : const [
          LiftSetChip(label: 'Set 1', value: '12', state: LiftSetState.done),
          LiftSetChip(label: 'Set 2', state: LiftSetState.skipped),
          LiftSetChip(label: 'Set 3', state: LiftSetState.current),
          LiftSetChip(label: 'Set 4', value: '10', state: LiftSetState.toDo),
        ],
  doneSubLabel: strip != null
      ? 'Log 11 reps · then 0:15 to reach Push-Ups'
      : 'Log 11 reps',
  onStep: (f, d) => log.steps.add((f, d)),
  onTapValue: log.taps.add,
  onChipTap: log.chips.add,
  onDone: () => log.done++,
);

LiftView _timed(_Log log) => LiftView(
  title: 'Plank',
  subtitle: 'Set 1 of 3',
  mode: LiftMode.timed,
  time: '0:45',
  historyLine: 'Best 0:52',
  sets: const [
    LiftSetChip(label: 'Set 1', state: LiftSetState.current),
    LiftSetChip(label: 'Set 2', value: '0:45', state: LiftSetState.toDo),
    LiftSetChip(label: 'Set 3', value: '0:45', state: LiftSetState.toDo),
  ],
  doneLabel: 'Start',
  doneSubLabel: 'Hold 0:45',
  onStep: (f, d) => log.steps.add((f, d)),
  onTapValue: log.taps.add,
  onChipTap: log.chips.add,
  onDone: () => log.done++,
);

const _strip = CircuitStrip(
  items: [
    CircuitStripItem(label: 'Now', title: 'Dips', isCurrent: true),
    CircuitStripItem(label: 'Then', title: 'Push-Ups'),
    CircuitStripItem(label: 'Then', title: 'Rest 1:30'),
  ],
);

/// How far the view would have to scroll; 0 means it all fits. (The test
/// font draws every glyph as a full em square, so text runs wider than on a
/// device: a fit here is a fit there.)
double _scrollExtent(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable).first)
    .position
    .maxScrollExtent;

void main() {
  for (final screen in _screens) {
    final size = '${screen.width.toInt()} × ${screen.height.toInt()}';

    group('at $size', () {
      testWidgets('weighted: renders and every callback fires', (tester) async {
        final log = _Log();
        await _pump(tester, screen, _topBar(log), _weighted(log));
        expect(tester.takeException(), isNull);
        if (screen == _screens.first) expect(_scrollExtent(tester), 0);

        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.text('Set 3 of 3 · target RIR 2'), findsOneWidget);
        expect(find.text('82.5'), findsOneWidget);
        expect(find.text('Last time 80 kg × 8 · RIR 2'), findsOneWidget);
        expect(
          find.text('Add weight · 2.5 kg up on last time'),
          findsOneWidget,
        );
        expect(find.text('Now'), findsOneWidget);
        expect(find.text('Log 82.5 kg × 8'), findsOneWidget);
        expect(find.text('27:20'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('More weight'));
        await tester.tap(find.bySemanticsLabel('Less weight'));
        await tester.tap(find.bySemanticsLabel('More reps'));
        await tester.tap(find.bySemanticsLabel('Fewer reps'));
        expect(log.steps, [
          (LiftField.weight, 1),
          (LiftField.weight, -1),
          (LiftField.reps, 1),
          (LiftField.reps, -1),
        ]);

        await tester.tap(find.text('82.5'));
        await tester.tap(find.text('8'));
        expect(log.taps, [LiftField.weight, LiftField.reps]);

        await tester.ensureVisible(find.text('82.5 × 7'));
        await tester.tap(find.text('82.5 × 7'));
        await tester.tap(find.text('Now')); // the current set is not a button
        expect(log.chips, [1]);

        await tester.tap(find.text('Done'));
        await tester.tap(find.bySemanticsLabel('Open the workout plan'));
        expect((log.done, log.plan), (1, 1));
      });

      testWidgets('bodyweight: one numeral, skipped and to-do chips', (
        tester,
      ) async {
        final log = _Log();
        await _pump(tester, screen, _topBar(log), _bodyweight(log));
        expect(tester.takeException(), isNull);
        if (screen == _screens.first) expect(_scrollExtent(tester), 0);

        expect(find.text('11'), findsOneWidget);
        expect(find.bySemanticsLabel('More weight'), findsNothing);
        expect(find.text('Skipped'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('More reps'));
        await tester.tap(find.bySemanticsLabel('Fewer reps'));
        await tester.tap(find.text('11'));
        expect(log.steps, [(LiftField.reps, 1), (LiftField.reps, -1)]);
        expect(log.taps, [LiftField.reps]);

        await tester.ensureVisible(find.text('Set 4'));
        await tester.tap(find.text('Skipped'));
        await tester.tap(find.text('Set 4'));
        await tester.tap(find.text('12'));
        expect(log.chips, [0]);

        await tester.tap(find.text('Done'));
        expect(log.done, 1);
      });

      testWidgets('timed: the target time and a Start button', (tester) async {
        final log = _Log();
        await _pump(tester, screen, _topBar(log), _timed(log));
        expect(tester.takeException(), isNull);
        if (screen == _screens.first) expect(_scrollExtent(tester), 0);

        expect(find.text('Start'), findsOneWidget);
        expect(find.text('Hold 0:45'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('More time'));
        await tester.tap(find.bySemanticsLabel('Less time'));
        await tester.tap(
          find.bySemanticsLabel('Target time 0:45, tap to type'),
        );
        expect(log.steps, [(LiftField.time, 1), (LiftField.time, -1)]);
        expect(log.taps, [LiftField.time]);

        await tester.tap(find.text('Start'));
        expect(log.done, 1);
      });

      testWidgets('circuit: the strip and the chained Done label', (
        tester,
      ) async {
        final log = _Log();
        await _pump(
          tester,
          screen,
          _topBar(log, title: 'Circuit · round 2 of 3'),
          _bodyweight(log, strip: _strip),
        );
        expect(tester.takeException(), isNull);
        if (screen == _screens.first) expect(_scrollExtent(tester), 0);

        expect(find.text('Push-Ups'), findsOneWidget);
        expect(find.text('Rest 1:30'), findsOneWidget);
        expect(
          find.text('Log 11 reps · then 0:15 to reach Push-Ups'),
          findsOneWidget,
        );

        await tester.tap(find.bySemanticsLabel('More reps'));
        await tester.tap(find.text('Done'));
        expect(log.steps, [(LiftField.reps, 1)]);
        expect(log.done, 1);
      });
    });
  }

  testWidgets('a field at its minimum disables its minus only', (tester) async {
    final log = _Log();
    await _pump(
      tester,
      _screens.first,
      _topBar(log),
      _weighted(log, minimum: {LiftField.weight}),
    );
    await tester.tap(find.bySemanticsLabel('Less weight'));
    await tester.tap(find.bySemanticsLabel('More weight'));
    expect(log.steps, [(LiftField.weight, 1)]);
  });

  testWidgets('lays out the same under a flood (StateFlood builds it twice)', (
    tester,
  ) async {
    final log = _Log();
    await _pump(
      tester,
      _screens.last,
      _topBar(log),
      _weighted(log),
      flood: FloodColors.rest,
    );
    expect(tester.takeException(), isNull);
    final copies = find.text('Bench Press');
    expect(copies, findsNWidgets(2));
    expect(tester.getTopLeft(copies.first), tester.getTopLeft(copies.last));
  });

  testWidgets('top bar fills segments and reads its semantics', (tester) async {
    final log = _Log();
    await _pump(tester, _screens.last, _topBar(log), const SizedBox.shrink());
    expect(find.bySemanticsLabel('Exercise 2 of 5'), findsOneWidget);
    final fills = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .map((b) => b.widthFactor)
        .toList();
    expect(fills, [1, 0.66, 0, 0, 0]);
  });
}
