// Motion of the session views (motion spec §5 "A set is logged", "New best",
// "Finish"; plan ticket R5): the Finish count-up and fades, the top bar's
// segment fill and the Rest new-best swell. Each one ends on the frame the
// view showed before it moved, keeps both StateFlood copies on the same
// frame, and is a cut under reduced motion.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/exercise_tracking_mode.dart';
import 'package:workout_tracker/screens/log/widgets/finish_view.dart';
import 'package:workout_tracker/screens/log/widgets/rest_view.dart';
import 'package:workout_tracker/screens/log/widgets/session_top_bar.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/state_flood.dart';

/// One theme instance, so a re-pump does not start MaterialApp's theme lerp.
final _theme = AppThemeData.session();

/// Pumps [child] in the session theme, under a half-full [StateFlood] when
/// [flood] is given, with reduced motion when [reduced].
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool reduced = false,
  FloodColors? flood,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme,
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: page!,
      ),
      home: Scaffold(
        body: flood == null
            ? child
            : StateFlood(
                flood: flood,
                level: const AlwaysStoppedAnimation(0.5),
                child: child,
              ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- Finish

FinishView _finish({VoidCallback? onSave}) => FinishView(
  workoutName: 'Push day A',
  elapsed: const Duration(minutes: 52, seconds: 40),
  sets: 15,
  volumeKg: 4900,
  volumeChangePercent: 6.2,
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
  ],
  rir: const Text('RIR slot'),
  onBack: () {},
  onSave: onSave ?? () {},
);

/// The opacity the nearest [FadeTransition] above [text] gives it.
double _opacityOf(WidgetTester tester, String text) => tester
    .widget<FadeTransition>(
      find
          .ancestor(of: find.text(text), matching: find.byType(FadeTransition))
          .first,
    )
    .opacity
    .value;

const _endStats = ['52:40', '15', '4.9 t'];
const _lines = [
  '▲ 6.2% volume on your last Push day A',
  '1 new best · Bench Press 82.5 kg × 8',
  'Bench Press',
];

// ---------------------------------------------------------------- Top bar

SessionTopBar _bar(List<double> segments) => SessionTopBar(
  segments: segments,
  title: 'Push day A · exercise 1 of 2',
  elapsed: '3:20',
  onOpenPlan: () {},
);

/// The fill of every segment, in tree order (two copies under a flood).
List<double> _fills(WidgetTester tester) => tester
    .widgetList<FractionallySizedBox>(
      find.descendant(
        of: find.byType(SessionTopBar),
        matching: find.byType(FractionallySizedBox),
      ),
    )
    .map((b) => b.widthFactor!)
    .toList();

// ---------------------------------------------------------------- Rest

RestView _rest({bool isNewBest = true, Duration delay = Duration.zero}) =>
    RestView(
      logged: isNewBest ? 'New best · 82.5 kg × 8' : 'Set 1 logged',
      isNewBest: isNewBest,
      newBestSwellDelay: delay,
      beats: 'Beats 80 kg × 8 from 20 Nov',
      countdown: '1:48',
      nextValue: '82.5 kg × 8',
      onAdjust: (_) {},
      primaryLabel: 'Start set 2',
      onPrimary: () {},
    );

/// The scale of every copy of the logged headline.
List<double> _scales(WidgetTester tester, String logged) => tester
    .widgetList<Transform>(
      find.ancestor(of: find.text(logged), matching: find.byType(Transform)),
    )
    .map((t) => t.transform.getMaxScaleOnAxis())
    .toList();

void main() {
  group('FinishView', () {
    testWidgets('counts up from zero and ends on exactly today\'s values', (
      tester,
    ) async {
      await _pump(tester, _finish());

      // First frame: the numerals start at zero, the lines are hidden.
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0 kg'), findsOneWidget);
      for (final line in _lines) {
        expect(_opacityOf(tester, line), 0);
      }

      // Mid count: neither zero nor the end.
      await tester.pump(AppMotion.count ~/ 3);
      for (final stat in _endStats) {
        expect(find.text(stat), findsNothing);
      }

      // The count ends on today's values; the lines are still to come.
      await tester.pump(AppMotion.count);
      for (final stat in _endStats) {
        expect(find.text(stat), findsOneWidget);
      }

      await tester.pump(FinishView.revealDuration);
      for (final stat in _endStats) {
        expect(find.text(stat), findsOneWidget);
      }
      for (final line in _lines) {
        expect(_opacityOf(tester, line), 1);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the lines fade in one after another, after the count', (
      tester,
    ) async {
      await _pump(tester, _finish());
      // Just after the count, with one stagger gone: the first line is
      // further along than the second, the second than the third.
      await tester.pump(AppMotion.count + AppMotion.stagger * 2);
      final o = [for (final l in _lines) _opacityOf(tester, l)];
      expect(o[0], greaterThan(o[1]));
      expect(o[1], greaterThan(o[2]));
      expect(o[0], lessThan(1));
    });

    testWidgets('the RIR row and Save are live from the first frame', (
      tester,
    ) async {
      var saves = 0;
      await _pump(tester, _finish(onSave: () => saves++));
      // Not faded: only the route's own transitions sit above it.
      expect(_opacityOf(tester, 'RIR slot'), 1);
      await tester.tap(find.text('Save workout'));
      expect(saves, 1);
      await tester.pump(FinishView.revealDuration);
    });

    testWidgets('reduced motion shows the end values at once', (tester) async {
      await _pump(tester, _finish(), reduced: true);
      for (final stat in _endStats) {
        expect(find.text(stat), findsOneWidget);
      }
      for (final line in _lines) {
        expect(_opacityOf(tester, line), 1);
      }
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('both copies under a flood show the same frame', (
      tester,
    ) async {
      await _pump(tester, _finish(), flood: FloodColors.rest);
      await tester.pump(AppMotion.count ~/ 2);
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .toList();
      final half = texts.length ~/ 2;
      expect(texts.sublist(0, half), texts.sublist(half));
      await tester.pump(FinishView.revealDuration);
    });
  });

  group('SessionTopBar', () {
    testWidgets('the first build shows the fills as given', (tester) async {
      await _pump(tester, _bar(const [1, 0.5]));
      expect(_fills(tester), [1, 0.5]);
    });

    testWidgets('a logged set slides its segment to the new fill', (
      tester,
    ) async {
      await _pump(tester, _bar(const [0, 0]));
      await _pump(tester, _bar(const [0.5, 0]));
      await tester.pump(AppMotion.rise ~/ 2);
      final mid = _fills(tester).first;
      expect(mid, greaterThan(0));
      expect(mid, lessThan(0.5));
      expect(_fills(tester).last, 0);

      await tester.pump(AppMotion.rise);
      expect(_fills(tester), [0.5, 0]);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('reduced motion is a cut', (tester) async {
      await _pump(tester, _bar(const [0, 0]), reduced: true);
      await _pump(tester, _bar(const [1, 0]), reduced: true);
      expect(_fills(tester), [1, 0]);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('both copies under a flood fill on the same frame', (
      tester,
    ) async {
      await _pump(tester, _bar(const [0]), flood: FloodColors.rest);
      await _pump(tester, _bar(const [1]), flood: FloodColors.rest);
      await tester.pump(AppMotion.rise ~/ 3);
      final fills = _fills(tester);
      expect(fills, hasLength(2));
      expect(fills.first, greaterThan(0));
      expect(fills.first, lessThan(1));
      expect(fills.first, fills.last);
      await tester.pump(AppMotion.rise);
    });
  });

  group('RestView new-best swell', () {
    const best = 'New best · 82.5 kg × 8';

    testWidgets('swells once to 1.06 and back over settle', (tester) async {
      await _pump(tester, _rest());
      expect(_scales(tester, best), [1]);
      final beatsAt = tester.getTopLeft(
        find.text('Beats 80 kg × 8 from 20 Nov'),
      );

      var peak = 1.0;
      for (var t = 0; t < 12; t++) {
        await tester.pump(AppMotion.settle ~/ 12);
        peak = peak < _scales(tester, best).single
            ? _scales(tester, best).single
            : peak;
        // A paint transform: nothing below moves.
        expect(
          tester.getTopLeft(find.text('Beats 80 kg × 8 from 20 Nov')),
          beatsAt,
        );
      }
      expect(peak, greaterThan(1.04));
      expect(peak, lessThanOrEqualTo(RestView.newBestSwellScale + 1e-9));

      await tester.pump(AppMotion.settle);
      expect(_scales(tester, best), [1]);
      expect(tester.hasRunningAnimations, isFalse);

      // Once: a rebuild (the countdown ticking) does not swell again.
      await _pump(tester, _rest());
      await tester.pump(AppMotion.settle ~/ 2);
      expect(_scales(tester, best), [1]);
    });

    testWidgets('waits for the flood to fill when given a delay', (
      tester,
    ) async {
      await _pump(tester, _rest(delay: AppMotion.rise));
      await tester.pump(AppMotion.rise - const Duration(milliseconds: 20));
      expect(_scales(tester, best), [1]);
      await tester.pump(AppMotion.settle ~/ 2);
      expect(_scales(tester, best).single, greaterThan(1));
      await tester.pump(AppMotion.settle);
      expect(_scales(tester, best), [1]);
    });

    testWidgets('a plain rest does not swell; a later new best does', (
      tester,
    ) async {
      await _pump(tester, _rest(isNewBest: false));
      await tester.pump(AppMotion.settle ~/ 2);
      expect(_scales(tester, 'Set 1 logged'), [1]);
      expect(tester.hasRunningAnimations, isFalse);

      await _pump(tester, _rest());
      await tester.pump(AppMotion.settle ~/ 2);
      expect(_scales(tester, best).single, greaterThan(1));
      await tester.pump(AppMotion.settle);
    });

    testWidgets('both copies under the best flood swell together', (
      tester,
    ) async {
      await _pump(tester, _rest(), flood: FloodColors.best);
      await tester.pump(AppMotion.settle ~/ 3);
      final scales = _scales(tester, best);
      expect(scales, hasLength(2));
      expect(scales.first, greaterThan(1));
      expect(scales.first, scales.last);
      await tester.pump(AppMotion.settle);
    });

    testWidgets('reduced motion: no swell', (tester) async {
      await _pump(tester, _rest(), reduced: true);
      expect(_scales(tester, best), [1]);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
