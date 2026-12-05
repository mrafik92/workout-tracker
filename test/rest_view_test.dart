import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/rest_view.dart';
import 'package:workout_tracker/screens/log/widgets/rir_row.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/state_flood.dart';

/// The three designs: `rest.html`, `rest-new-best.html`,
/// `rest-next-exercise.html`.
enum _Variant { rest, newBest, nextExercise }

class _Log {
  final adjusts = <int>[];
  final rirs = <int>[];
  var primary = 0;
  var edits = 0;
}

RestView _view(_Variant v, _Log log, {double? rir = 1}) {
  final rirRow = RirRow(value: rir, target: 2, onSelected: log.rirs.add);
  switch (v) {
    case _Variant.rest:
      return RestView(
        logged: 'Set 2 logged · 82.5 kg × 7',
        onEditLogged: () => log.edits++,
        countdown: '1:12',
        countdownSemantics: '1 minute 12 seconds of rest left',
        total: 'of 2:00',
        rir: rirRow,
        nextLabel: 'Next · set 3 of 3',
        nextValue: '82.5 kg × 8',
        onAdjust: log.adjusts.add,
        primaryLabel: 'Start set 3',
        onPrimary: () => log.primary++,
      );
    case _Variant.newBest:
      return RestView(
        logged: 'New best · 82.5 kg × 8',
        isNewBest: true,
        beats: 'Beats 80 kg × 8 from 20 Nov',
        onEditLogged: () => log.edits++,
        countdown: '1:48',
        total: 'of 2:00',
        rir: rirRow,
        nextLabel: 'Next · set 2 of 3',
        nextValue: '82.5 kg × 8',
        onAdjust: log.adjusts.add,
        primaryLabel: 'Start set 2',
        onPrimary: () => log.primary++,
      );
    case _Variant.nextExercise:
      // The design leaves the RIR row out; it is kept here as the worst case
      // for height (the last set of an exercise still asks for RIR).
      return RestView(
        logged: 'Bench Press done · 82.5 kg × 8, 7, 8',
        onEditLogged: () => log.edits++,
        countdown: '0:30',
        total: 'of 2:00',
        rir: rirRow,
        nextLabel: 'Next up',
        setUpHint: '1:00 to set up after this rest',
        nextExercise: 'Incline DB Bench Press',
        nextDetail: '3 sets · 8–12 reps · target RIR 2',
        nextFigure: const Placeholder(key: ValueKey('figure')),
        nextValue: '26 kg × 8',
        nextHistory: 'Last time 24 kg × 12, 11, 10',
        nextAdvice: 'Add weight · 2 kg up on last time',
        onAdjust: log.adjusts.add,
        primaryLabel: 'Skip to set-up',
        onPrimary: () => log.primary++,
      );
  }
}

FloodColors _floodFor(_Variant v) =>
    v == _Variant.newBest ? FloodColors.best : FloodColors.rest;

/// Pumps [child] the way the stage host will: a full-screen [StateFlood]
/// with the design's padding and a stand-in for the 60 px top bar.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required Size size,
  required FloodColors flood,
  required double level,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppThemeData.session(),
      home: StateFlood(
        flood: flood,
        level: AlwaysStoppedAnimation(level),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 56, 20, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 60), // the session top bar
              const SizedBox(height: 12),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  const sizes = {'390x844': Size(390, 844), '360x640': Size(360, 640)};

  for (final variant in _Variant.values) {
    for (final entry in sizes.entries) {
      for (final level in [0.0, 1.0]) {
        testWidgets(
          '${variant.name} at ${entry.key}, level $level: lays out without '
          'overflow under both inks',
          (tester) async {
            final log = _Log();
            await _pump(
              tester,
              _view(variant, log),
              size: entry.value,
              flood: _floodFor(variant),
              level: level,
            );
            expect(tester.takeException(), isNull);

            // Built twice: once per ink.
            final inks = tester
                .widgetList<SessionInk>(find.byType(SessionInk))
                .toList();
            expect(inks.map((i) => i.onFlood), [false, true]);
            expect(find.byType(RestView), findsNWidgets(2));
            expect(find.text('Rest'), findsNWidgets(2));
            expect(find.byType(RirRow), findsNWidgets(2));

            // Each copy paints its text in its own ink.
            final countdown = switch (variant) {
              _Variant.rest => '1:12',
              _Variant.newBest => '1:48',
              _Variant.nextExercise => '0:30',
            };
            final colors = tester
                .widgetList<Text>(find.text(countdown))
                .map((t) => t.style!.color)
                .toList();
            expect(colors, [FloodColors.ground.text, _floodFor(variant).text]);

            // The copies lay out identically.
            expect(
              tester.getRect(find.text(countdown).at(0)),
              tester.getRect(find.text(countdown).at(1)),
            );
          },
        );
      }
    }
  }

  testWidgets('next exercise at 390x844 shows the figure, history and advice', (
    tester,
  ) async {
    await _pump(
      tester,
      _view(_Variant.nextExercise, _Log()),
      size: sizes['390x844']!,
      flood: FloodColors.rest,
      level: 0.2,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const ValueKey('figure')).first),
      const Size.square(RestView.figureSize),
    );
    expect(
      find.text('Next up · 1:00 to set up after this rest'),
      findsNWidgets(2),
    );
    expect(find.text('Last time 24 kg × 12, 11, 10'), findsNWidgets(2));
    expect(find.text('Add weight · 2 kg up on last time'), findsNWidgets(2));
    expect(find.text('Skip to set-up'), findsNWidgets(2));
  });

  testWidgets('next exercise at 360x640 goes compact: smaller figure, '
      'no history or advice', (tester) async {
    await _pump(
      tester,
      _view(_Variant.nextExercise, _Log()),
      size: sizes['360x640']!,
      flood: FloodColors.rest,
      level: 0.2,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const ValueKey('figure')).first),
      const Size.square(RestView.compactFigureSize),
    );
    expect(find.text('Last time 24 kg × 12, 11, 10'), findsNothing);
    expect(find.text('Add weight · 2 kg up on last time'), findsNothing);
    expect(find.text('Incline DB Bench Press'), findsNWidgets(2));
  });

  testWidgets('new best shows the beats line; plain rest does not', (
    tester,
  ) async {
    await _pump(
      tester,
      _view(_Variant.newBest, _Log()),
      size: sizes['390x844']!,
      flood: FloodColors.best,
      level: 0.9,
    );
    expect(find.text('Beats 80 kg × 8 from 20 Nov'), findsNWidgets(2));
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(2));

    await _pump(
      tester,
      _view(_Variant.rest, _Log()),
      size: sizes['390x844']!,
      flood: FloodColors.rest,
      level: 0.6,
    );
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  testWidgets('meaning colours on the ground, the ink on the flood', (
    tester,
  ) async {
    await _pump(
      tester,
      _view(_Variant.newBest, _Log()),
      size: sizes['390x844']!,
      flood: FloodColors.best,
      level: 0.5,
    );
    final stars = tester
        .widgetList<Icon>(find.byIcon(Icons.star_rounded))
        .map((i) => i.color)
        .toList();
    expect(stars, [AppColors.session.gold, FloodColors.best.text]);
    final edits = tester
        .widgetList<Text>(find.text('Edit'))
        .map((t) => t.style!.color)
        .toList();
    expect(edits, [AppColors.session.accent, FloodColors.best.text]);
  });

  for (final level in [0.0, 1.0]) {
    for (final variant in _Variant.values) {
      testWidgets('${variant.name}, level $level: every callback fires', (
        tester,
      ) async {
        final log = _Log();
        await _pump(
          tester,
          _view(variant, log),
          size: sizes['360x640']!,
          flood: _floodFor(variant),
          level: level,
        );

        await tester.tap(find.bySemanticsLabel('15 seconds less rest'));
        await tester.tap(find.bySemanticsLabel('15 seconds more rest'));
        expect(log.adjusts, [-15, 15]);

        await tester.tap(find.text(_view(variant, log).primaryLabel).first);
        expect(log.primary, 1);

        await tester.tap(find.text('Edit').first);
        expect(log.edits, 1);

        await tester.tap(find.text('5+').first);
        await tester.tap(find.text('0').first);
        expect(log.rirs, [5, 0]);
      });
    }
  }

  testWidgets('null callbacks disable the buttons and hide Edit', (
    tester,
  ) async {
    await _pump(
      tester,
      const RestView(
        logged: 'Set 1 logged · 0:45',
        countdown: '0:30',
        nextValue: '0:45',
        onAdjust: null,
        primaryLabel: 'Start set 2',
        onPrimary: null,
      ),
      size: sizes['390x844']!,
      flood: FloodColors.rest,
      level: 0.5,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Edit'), findsNothing);
    expect(find.byType(RirRow), findsNothing);
    expect(find.text('of 2:00'), findsNothing);
    await tester.tap(find.text('Start set 2').first);
    expect(tester.takeException(), isNull);
  });

  testWidgets('countdown reads out its semantics label once', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      _view(_Variant.rest, _Log()),
      size: sizes['390x844']!,
      flood: FloodColors.rest,
      level: 1,
    );
    expect(
      find.bySemanticsLabel('1 minute 12 seconds of rest left'),
      findsOneWidget,
    );
    handle.dispose();
  });
}
