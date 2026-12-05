import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/active_session_controller.dart';
import 'package:workout_tracker/screens/log/widgets/lift_view.dart';
import 'package:workout_tracker/screens/log/widgets/ready_view.dart';
import 'package:workout_tracker/screens/log/widgets/session_top_bar.dart';
import 'package:workout_tracker/theme/app_theme.dart';

const _screens = [Size(390, 844), Size(360, 640)];

/// Records every callback and every motion a figure was asked for.
class _Log {
  final calls = <String>[];
  final motions = <String, List<ReadyFigureMotion>>{};

  ReadyFigureBuilder figure(String name) => (context, motion) {
    (motions[name] ??= []).add(motion);
    return SizedBox.expand(key: ValueKey('figure-$name'));
  };

  ReadyFigureMotion last(String name) => motions[name]!.last;
}

const _stats = [
  ReadyStat(label: 'Exercises', value: '5'),
  ReadyStat(label: 'Sets', value: '15'),
  ReadyStat(label: 'Minutes, about', value: '50'),
];

List<ReadyItem> _startItems(_Log log) => [
  ReadyItem.exercise(
    ReadyExercise(
      name: 'Overhead Press',
      summary: '3 × 6–10 · 50 kg',
      figure: log.figure('Overhead Press'),
      marker: 'Same',
    ),
  ),
  ReadyItem.exercise(
    ReadyExercise(
      name: 'Bench Press',
      summary: '3 × 8–12 · 82.5 kg',
      figure: log.figure('Bench Press'),
      marker: '+2.5 kg',
      markerTone: ReadyMarkerTone.accent,
    ),
  ),
  ReadyItem.exercise(
    ReadyExercise(
      name: 'Incline DB Bench Press',
      summary: '3 × 8–12 · 26 kg',
      figure: log.figure('Incline DB Bench Press'),
      marker: '+2 kg',
      markerTone: ReadyMarkerTone.accent,
    ),
  ),
  ReadyItem.exercise(
    ReadyExercise(
      name: 'Tricep Pushdowns',
      summary: '3 × 10–15 · 35 kg',
      figure: log.figure('Tricep Pushdowns'),
      marker: '+1 rep',
      markerTone: ReadyMarkerTone.accent,
    ),
  ),
  ReadyItem.exercise(
    ReadyExercise(
      name: 'Plank',
      summary: '3 × 0:45',
      figure: log.figure('Plank'),
      marker: '+5 s',
      markerTone: ReadyMarkerTone.accent,
    ),
  ),
];

ReadyView _start(_Log log, {List<ReadyItem>? items}) => ReadyView(
  context: 'Hypertrophy · week 3 of 8',
  title: 'Push day A',
  stats: _stats,
  focus: 'Add weight on 2 of 5 lifts today',
  items: items ?? _startItems(log),
  primarySubLabel: 'First: Overhead Press · 50 kg × 8',
  onClose: () => log.calls.add('close'),
  onEditPlan: () => log.calls.add('edit'),
  onPrimary: () => log.calls.add('primary'),
);

ReadyView _resume(_Log log) => ReadyView(
  context: 'Paused 25 min ago',
  title: 'Push day A',
  stats: const [
    ReadyStat(label: 'Sets done', value: '6'),
    ReadyStat(label: 'Sets left', value: '9'),
    ReadyStat(label: 'Time so far', value: '21:40'),
  ],
  items: [
    ReadyItem.exercise(
      ReadyExercise(
        name: 'Overhead Press',
        summary: '50 kg × 8, 8, 7',
        figure: log.figure('Overhead Press'),
        state: ReadyRowState.done,
      ),
    ),
    ReadyItem.exercise(
      ReadyExercise(
        name: 'Bench Press',
        summary: '82.5 kg × 8, 7, 8',
        figure: log.figure('Bench Press'),
        state: ReadyRowState.done,
      ),
    ),
    ReadyItem.exercise(
      ReadyExercise(
        name: 'Incline DB Bench Press',
        summary: '3 × 8–12 · 26 kg',
        figure: log.figure('Incline DB Bench Press'),
        state: ReadyRowState.next,
      ),
    ),
    ReadyItem.exercise(
      ReadyExercise(
        name: 'Tricep Pushdowns',
        summary: '3 × 10–15 · 35 kg',
        figure: log.figure('Tricep Pushdowns'),
      ),
    ),
    ReadyItem.exercise(
      ReadyExercise(
        name: 'Plank',
        summary: '3 × 0:45',
        figure: log.figure('Plank'),
      ),
    ),
  ],
  primaryLabel: 'Resume',
  primarySubLabel: 'Incline DB Bench Press · set 1 of 3',
  onClose: () => log.calls.add('close'),
  onPrimary: () => log.calls.add('primary'),
  onStartOver: () => log.calls.add('start over'),
  onDiscard: () => log.calls.add('discard'),
);

/// The stage placement Lift has in the screen: 20 px margins and
/// [AppSpace.lg] at the bottom (`_stageLayout`).
Widget _stage(Widget child) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpace.lg),
  child: child,
);

Future<void> _pump(
  WidgetTester tester,
  Size screen,
  Widget view, {
  bool reduced = false,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppThemeData.session(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(body: SafeArea(child: _stage(view))),
    ),
  );
}

double _opacityOf(WidgetTester tester, String text) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  for (final screen in _screens) {
    final size = '${screen.width.toInt()} × ${screen.height.toInt()}';

    testWidgets('start form at $size: everything shows, nothing overflows', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, screen, _start(log));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final text in [
        'Hypertrophy · week 3 of 8',
        'Push day A',
        'Exercises',
        'Sets',
        'Minutes, about',
        '50',
        'Add weight on 2 of 5 lifts today',
        'Edit plan',
        'Start',
        'First: Overhead Press · 50 kg × 8',
        'Overhead Press',
        '3 × 6–10 · 50 kg',
        'Same',
        '+2.5 kg',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Start over'), findsNothing);
      expect(find.text('Discard workout'), findsNothing);
      expect(find.bySemanticsLabel('Close without starting'), findsOneWidget);

      // The button is at the bottom of the stage, at Lift's size.
      final button = tester.getRect(
        find
            .ancestor(of: find.text('Start'), matching: find.byType(SizedBox))
            .first,
      );
      expect(button.bottom, screen.height - AppSpace.lg);
      expect(
        button.height,
        screen.height < ReadyView.compactBelow
            ? LiftView.compactDoneHeight
            : LiftView.doneHeight,
      );
    });

    testWidgets('resume form at $size: states, actions, no focus', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, screen, _resume(log));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final text in [
        'Paused 25 min ago',
        'Sets done',
        'Sets left',
        'Time so far',
        '21:40',
        'Resume',
        'Incline DB Bench Press · set 1 of 3',
        'Next',
        '50 kg × 8, 8, 7',
        'Start over',
        'Discard workout',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Edit plan'), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      expect(
        find.bySemanticsLabel('Close and keep the workout paused'),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('figure-Overhead Press'))).height,
        ReadyView.thumbSize,
      );
    });
  }

  testWidgets('the button sits where Lift puts Done', (tester) async {
    for (final screen in _screens) {
      final log = _Log();
      await _pump(tester, screen, _start(log));
      await tester.pumpAndSettle();
      final ready = tester.getRect(
        find
            .ancestor(of: find.text('Start'), matching: find.byType(SizedBox))
            .first,
      );

      // Lift as the screen lays it out: the top bar, a gap, the view.
      await _pump(
        tester,
        screen,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SessionTopBar(
              segments: const [0, 0],
              title: 'Push day A · exercise 1 of 2',
              elapsed: '0:00',
              onOpenPlan: () {},
            ),
            const SizedBox(height: AppSpace.lg),
            Expanded(
              child: LiftView(
                title: 'Overhead Press',
                subtitle: 'Set 1 of 3',
                mode: LiftMode.weighted,
                weight: '50',
                reps: '8',
                doneSubLabel: 'Log 50 kg × 8',
                onStep: null,
                onTapValue: null,
                onChipTap: null,
                onDone: () {},
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final lift = tester.getRect(
        find
            .ancestor(of: find.text('Done'), matching: find.byType(SizedBox))
            .first,
      );
      expect(ready, lift, reason: '$screen');
    }
  });

  testWidgets('twelve exercises scroll under a fixed button', (tester) async {
    final log = _Log();
    final items = [
      for (var i = 1; i <= 12; i++)
        ReadyItem.exercise(
          ReadyExercise(
            name: 'Exercise $i',
            summary: '3 × 8–12 · ${20 + i} kg',
            figure: log.figure('Exercise $i'),
            marker: 'New',
          ),
        ),
    ];
    await _pump(tester, const Size(360, 640), _start(log, items: items));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final before = tester.getRect(find.text('Start'));
    expect(find.text('Exercise 12'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Exercise 12'),
      100,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    expect(find.text('Exercise 12'), findsOneWidget);
    expect(tester.getRect(find.text('Start')), before);
    expect(tester.getRect(find.text('Start')).bottom, lessThanOrEqualTo(640));

    // Rows scrolled in after the arrival are already there.
    expect(_opacityOf(tester, 'Exercise 12'), 1);
    expect(log.last('Exercise 12'), ReadyFigureMotion.loop);
  });

  testWidgets('a circuit is one group: its name, rounds and exercises', (
    tester,
  ) async {
    final log = _Log();
    final items = [
      ReadyItem.exercise(
        ReadyExercise(
          name: 'Bench Press',
          summary: '3 × 8–12 · 82.5 kg',
          figure: log.figure('Bench Press'),
          marker: '+2.5 kg',
          markerTone: ReadyMarkerTone.accent,
        ),
      ),
      ReadyItem.circuit(
        name: 'Arm circuit',
        summary: '3 rounds · 2 exercises',
        exercises: [
          ReadyExercise(
            name: 'Curls',
            summary: '10–12 reps · 12 kg',
            figure: log.figure('Curls'),
            marker: 'Same',
          ),
          ReadyExercise(
            name: 'Tricep Pushdowns',
            summary: '10–15 reps · 35 kg',
            figure: log.figure('Tricep Pushdowns'),
            marker: '+1 rep',
            markerTone: ReadyMarkerTone.accent,
          ),
        ],
      ),
    ];
    await _pump(tester, const Size(390, 844), _start(log, items: items));
    await tester.pumpAndSettle();

    expect(find.text('Arm circuit'), findsOneWidget);
    expect(find.text('3 rounds · 2 exercises'), findsOneWidget);
    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
    // The exercises sit under the circuit, indented.
    final circuit = tester.getTopLeft(find.text('Arm circuit'));
    final curls = tester.getTopLeft(find.text('Curls'));
    final pushdowns = tester.getTopLeft(find.text('Tricep Pushdowns'));
    expect(curls.dy, greaterThan(circuit.dy));
    expect(pushdowns.dy, greaterThan(curls.dy));
    expect(curls.dx, greaterThan(circuit.dx));
    expect(find.text('+1 rep'), findsOneWidget);
    // Every exercise keeps moving, circuit stations too.
    expect(log.last('Bench Press'), ReadyFigureMotion.loop);
    expect(log.last('Curls'), ReadyFigureMotion.loop);
  });

  testWidgets('every callback fires', (tester) async {
    final log = _Log();
    await _pump(tester, const Size(390, 844), _start(log));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Close without starting'));
    await tester.tap(find.text('Edit plan'));
    await tester.tap(find.text('Start'));
    expect(log.calls, ['close', 'edit', 'primary']);

    final resumeLog = _Log();
    await _pump(tester, const Size(390, 844), _resume(resumeLog));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel('Close and keep the workout paused'),
    );
    await tester.tap(find.text('Resume'));
    await tester.tap(find.text('Start over'));
    await tester.tap(find.text('Discard workout'));
    expect(resumeLog.calls, ['close', 'primary', 'start over', 'discard']);
  });

  testWidgets('rows arrive staggered; each figure starts moving as it lands', (
    tester,
  ) async {
    final log = _Log();
    await _pump(tester, const Size(390, 844), _start(log));

    // First frame: title, numerals and button are there, rows are not.
    expect(_opacityOf(tester, 'Overhead Press'), 0);
    expect(find.text('Push day A'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Push day A'),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(log.last('Overhead Press'), ReadyFigureMotion.still);
    expect(log.last('Bench Press'), ReadyFigureMotion.still);

    // The button works before the rows have landed.
    await tester.tap(find.text('Start'));
    expect(log.calls, ['primary']);

    // The first row lands after `settle`; the second a `stagger` later.
    await tester.pump(AppMotion.settle);
    expect(_opacityOf(tester, 'Overhead Press'), 1);
    expect(log.last('Overhead Press'), ReadyFigureMotion.loop);
    expect(_opacityOf(tester, 'Bench Press'), lessThan(1));
    expect(log.last('Bench Press'), ReadyFigureMotion.still);

    await tester.pump(AppMotion.stagger);
    expect(_opacityOf(tester, 'Bench Press'), 1);
    expect(log.last('Bench Press'), ReadyFigureMotion.loop);
    expect(_opacityOf(tester, 'Plank'), lessThan(1));

    await tester.pumpAndSettle();
    for (final name in [
      'Incline DB Bench Press',
      'Tricep Pushdowns',
      'Plank',
    ]) {
      expect(_opacityOf(tester, name), 1, reason: name);
      expect(log.last(name), ReadyFigureMotion.loop, reason: name);
    }
    expect(log.last('Overhead Press'), ReadyFigureMotion.loop);
    expect(
      ReadyView.arrivalDuration(5),
      AppMotion.stagger * 4 + AppMotion.settle,
    );
    expect(
      ReadyView.arrivalDuration(20),
      AppMotion.stagger * (ReadyView.maxStaggered - 1) + AppMotion.settle,
    );
  });

  testWidgets('resuming, exercises to do move and done ones hold still', (
    tester,
  ) async {
    final log = _Log();
    await _pump(tester, const Size(390, 844), _resume(log));
    await tester.pumpAndSettle();
    expect(log.last('Incline DB Bench Press'), ReadyFigureMotion.loop);
    expect(log.last('Plank'), ReadyFigureMotion.loop);
    expect(log.last('Overhead Press'), ReadyFigureMotion.still);
    expect(log.last('Bench Press'), ReadyFigureMotion.still);
  });

  testWidgets('reduced motion: every row is there at once, landed', (
    tester,
  ) async {
    final log = _Log();
    await _pump(tester, const Size(390, 844), _start(log), reduced: true);

    // No pump past the first frame.
    for (final name in [
      'Overhead Press',
      'Bench Press',
      'Incline DB Bench Press',
      'Tricep Pushdowns',
      'Plank',
    ]) {
      expect(_opacityOf(tester, name), 1, reason: name);
      expect(log.motions[name], isNot(contains(ReadyFigureMotion.still)));
    }
    expect(log.last('Overhead Press'), ReadyFigureMotion.loop);
    expect(log.last('Bench Press'), ReadyFigureMotion.loop);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
