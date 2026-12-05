import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/plan_sheet.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Done, done (circuit), current, to do, skipped, to do: a mixed plan.
const _items = [
  PlanItem.exercise(
    id: 1,
    state: PlanItemState.done,
    exercise: PlanExercise(
      name: 'Overhead Press',
      summary: 'Done · 50 kg × 8, 8, 7',
      loggedSets: [
        PlanLoggedSet(index: 0, label: 'Set 1 · 50 kg × 8'),
        PlanLoggedSet(index: 1, label: 'Set 2 · 50 kg × 8'),
        PlanLoggedSet(index: 2, label: 'Set 3 · 50 kg × 7'),
      ],
    ),
  ),
  PlanItem.circuit(
    id: 2,
    state: PlanItemState.done,
    name: 'Core circuit',
    summary: 'Done · 2 rounds',
    exercises: [
      PlanExercise(
        name: 'Plank',
        summary: '0:45, 0:40',
        loggedSets: [
          PlanLoggedSet(index: 0, label: 'Round 1 · 0:45'),
          PlanLoggedSet(index: 1, label: 'Round 2 · 0:40'),
        ],
      ),
      PlanExercise(name: 'Dead Bug', summary: '12, 12'),
    ],
  ),
  PlanItem.exercise(
    id: 3,
    state: PlanItemState.current,
    exercise: PlanExercise(
      name: 'Bench Press',
      summary: 'Set 3 of 3 · 82.5 kg × 8, 7',
      thumbnail: SizedBox(key: ValueKey('bench-figure')),
      loggedSets: [
        PlanLoggedSet(index: 0, label: 'Set 1 · 82.5 kg × 8'),
        PlanLoggedSet(index: 1, label: 'Set 2 · 82.5 kg × 7'),
      ],
    ),
  ),
  PlanItem.circuit(
    id: 4,
    state: PlanItemState.todo,
    name: 'Arm circuit',
    summary: '3 rounds · 2 exercises',
    exercises: [
      PlanExercise(name: 'Curls', summary: '10–12 reps'),
      PlanExercise(name: 'Tricep Pushdowns', summary: '10–15 reps'),
    ],
  ),
  PlanItem.exercise(
    id: 5,
    state: PlanItemState.skipped,
    exercise: PlanExercise(name: 'Dips', summary: 'Skipped'),
  ),
  PlanItem.exercise(
    id: 6,
    state: PlanItemState.todo,
    exercise: PlanExercise(
      name: 'Incline DB Bench Press',
      summary: '3 sets · 8–12 reps',
    ),
  ),
];

class _Log {
  final calls = <String>[];
}

Widget _host(_Log log, {List<PlanItem> items = _items}) => MaterialApp(
  theme: AppThemeData.session(),
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => showAppSheet<void>(
            context,
            builder: (_) => PlanSheet(
              title: 'Push day A',
              progress: PlanSheet.progressLabel(
                setsDone: 5,
                setsTotal: 15,
                exercisesToGo: 3,
              ),
              elapsed: '27:20',
              items: items,
              onReorder: (a, b) => log.calls.add('reorder $a $b'),
              onItemActions: (i) => log.calls.add('item $i'),
              onCircuitExerciseActions: (i, e) =>
                  log.calls.add('circuitEx $i $e'),
              onEditSet: (i, e, s) => log.calls.add('edit $i $e $s'),
              onAddExercise: () => log.calls.add('add'),
              onFinish: () => log.calls.add('finish'),
              onJump: (i) => log.calls.add('jump $i'),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester, _Log log, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_host(log));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  test('progressLabel', () {
    expect(
      PlanSheet.progressLabel(setsDone: 5, setsTotal: 15, exercisesToGo: 3),
      '5 of 15 sets · 3 exercises to go',
    );
    expect(
      PlanSheet.progressLabel(setsDone: 14, setsTotal: 15, exercisesToGo: 1),
      '14 of 15 sets · 1 exercise to go',
    );
    expect(
      PlanSheet.progressLabel(setsDone: 15, setsTotal: 15, exercisesToGo: 0),
      '15 of 15 sets',
    );
  });

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets(
      'renders a mixed plan at ${size.width.toInt()}×${size.height.toInt()} '
      'without overflow',
      (tester) async {
        await _open(tester, _Log(), size);
        expect(tester.takeException(), isNull);
        expect(find.text('Push day A'), findsOneWidget);
        expect(find.text('5 of 15 sets · 3 exercises to go'), findsOneWidget);
        expect(find.text('27:20'), findsOneWidget);
        expect(find.text('Overhead Press'), findsOneWidget);
        expect(find.text('Core circuit'), findsOneWidget);
        expect(find.text('Plank'), findsOneWidget);
        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.byKey(const ValueKey('bench-figure')), findsOneWidget);
        expect(find.text('Finish workout'), findsOneWidget);
        // Done rows show the check; the done circuit's header counts too.
        expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      },
    );
  }

  testWidgets('drag is offered only on to-do rows after the current one', (
    tester,
  ) async {
    await _open(tester, _Log(), const Size(390, 844));
    final listeners = tester
        .widgetList<ReorderableDragStartListener>(
          find.byType(ReorderableDragStartListener),
        )
        .map((l) => l.index)
        .toList();
    // Items 3 (arm circuit) and 5 (incline): not done 0, done circuit 1,
    // current 2, or skipped 4.
    expect(listeners, [3, 5]);
  });

  testWidgets('dragging a to-do row calls onReorder', (tester) async {
    final log = _Log();
    await _open(tester, log, const Size(390, 844));
    final handle = find.descendant(
      of: find.byKey(const ValueKey('plan-item-6')),
      matching: find.byType(ReorderableDragStartListener),
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(log.calls.where((c) => c.startsWith('reorder')), hasLength(1));
    expect(log.calls.single, startsWith('reorder 5 '));
  });

  testWidgets('actions, circuit exercise actions, jump, add and finish fire', (
    tester,
  ) async {
    final log = _Log();
    await _open(tester, log, const Size(390, 844));

    await tester.tap(find.byTooltip('Bench Press actions'));
    await tester.tap(find.byTooltip('Arm circuit actions'));
    await tester.tap(find.byTooltip('Tricep Pushdowns actions'));
    await tester.tap(find.byTooltip('Dips actions'));
    // Done rows carry no dots.
    expect(find.byTooltip('Overhead Press actions'), findsNothing);
    expect(find.byTooltip('Plank actions'), findsNothing);

    await tester.tap(find.text('Incline DB Bench Press'));
    await tester.ensureVisible(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add exercise'));
    await tester.tap(find.text('Finish workout'));
    await tester.pump();

    expect(log.calls, [
      'item 2',
      'item 3',
      'circuitEx 3 1',
      'item 4',
      'jump 5',
      'add',
      'finish',
    ]);
  });

  testWidgets('tapping a row with logged sets expands them; a set edits', (
    tester,
  ) async {
    final log = _Log();
    await _open(tester, log, const Size(390, 844));

    expect(find.text('Set 2 · 82.5 kg × 7'), findsNothing);
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set 2 · 82.5 kg × 7'));

    await tester.tap(find.text('Overhead Press'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set 3 · 50 kg × 7'));

    await tester.tap(find.text('Plank'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Round 2 · 0:40'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Round 2 · 0:40'));
    await tester.pump();

    expect(log.calls, ['edit 2 null 1', 'edit 0 null 2', 'edit 1 0 1']);
    expect(tester.takeException(), isNull);

    // Collapses again.
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
    expect(find.text('Set 2 · 82.5 kg × 7'), findsNothing);
  });

  testWidgets('PlanRow: default size, trailing, divider, and the flood ink', (
    tester,
  ) async {
    Widget row({bool divider = false}) => PlanRow(
      key: const ValueKey('row'),
      name: 'Bench Press',
      summary: '3 × 8–12 · 82.5 kg',
      divider: divider,
      trailing: const Text('+2.5 kg'),
    );
    Future<void> pump(Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: Scaffold(body: Column(children: [child])),
      ),
    );

    await pump(row());
    expect(
      tester.getSize(find.byKey(const ValueKey('row'))).height,
      PlanRow.rowHeight,
    );
    expect(find.text('+2.5 kg'), findsOneWidget);
    final plain = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const ValueKey('row')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(plain.decoration, isNull);

    await pump(row(divider: true));
    final lined = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const ValueKey('row')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(lined.decoration, isA<BoxDecoration>());

    // Inside a flood copy the row takes the flood's ink.
    await pump(
      const SessionInk(
        colors: FloodColors.best,
        onFlood: true,
        child: PlanRow(name: 'Bench Press', summary: '3 × 8–12'),
      ),
    );
    expect(
      tester.widget<Text>(find.text('Bench Press')).style!.color,
      FloodColors.best.text,
    );
    expect(
      tester.widget<Text>(find.text('3 × 8–12')).style!.color,
      FloodColors.best.muted,
    );
  });
}
