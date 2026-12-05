import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/exercise_motions.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/exercise_media.dart';
import 'package:workout_tracker/widgets/ui/motion_figure.dart';

/// The play-once option of MotionFigure and ExerciseMedia (motion spec §5
/// "Ready arrives"): a figure performs `plays` reps, then holds its still.
void main() {
  final bench = motionForKey('bench_press')!;

  Future<void> pump(WidgetTester tester, Widget child, {bool reduce = false}) =>
      tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppThemeData.session(),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: Center(child: child),
            ),
          ),
        ),
      );

  MotionPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter)
      .whereType<MotionPainter>()
      .single;

  testWidgets('plays: 1 performs one rep, then holds the still', (
    tester,
  ) async {
    await pump(tester, MotionFigure(motion: bench, size: 64, plays: 1));
    expect(painter(tester).animating(), isTrue);

    await tester.pump(Duration(milliseconds: bench.periodMs ~/ 2));
    expect(painter(tester).animating(), isTrue);

    await tester.pump(Duration(milliseconds: bench.periodMs ~/ 2 + 16));
    expect(painter(tester).animating(), isFalse);
    expect(painter(tester).stillPhase, bench.stillPhase);
    // Settles: nothing loops.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('plays: 2 performs two reps', (tester) async {
    await pump(tester, MotionFigure(motion: bench, size: 64, plays: 2));
    await tester.pump(Duration(milliseconds: bench.periodMs + 100));
    expect(painter(tester).animating(), isTrue);
    await tester.pump(Duration(milliseconds: bench.periodMs));
    expect(painter(tester).animating(), isFalse);
  });

  testWidgets('without plays the figure still loops', (tester) async {
    await pump(tester, MotionFigure(motion: bench, size: 64));
    await tester.pump(Duration(milliseconds: bench.periodMs * 3));
    expect(painter(tester).animating(), isTrue);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('a rebuild does not replay; a new plays value does', (
    tester,
  ) async {
    await pump(tester, MotionFigure(motion: bench, size: 64, plays: 1));
    await tester.pumpAndSettle();
    await pump(tester, MotionFigure(motion: bench, size: 64, plays: 1));
    expect(painter(tester).animating(), isFalse);
    // The first row keeps moving: dropping the count loops.
    await pump(tester, MotionFigure(motion: bench, size: 64));
    expect(painter(tester).animating(), isTrue);
  });

  testWidgets('ExerciseMedia passes plays to the figure', (tester) async {
    await pump(
      tester,
      const ExerciseMedia.raw(
        label: 'Bench Press',
        motionKey: 'bench_press',
        size: 44,
        plays: 1,
      ),
    );
    expect(tester.widget<MotionFigure>(find.byType(MotionFigure)).plays, 1);
    await tester.pumpAndSettle();
    expect(painter(tester).animating(), isFalse);
  });

  testWidgets('reduced motion: the still from the first frame', (tester) async {
    await pump(
      tester,
      MotionFigure(motion: bench, size: 64, plays: 1),
      reduce: true,
    );
    expect(painter(tester).animating(), isFalse);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
