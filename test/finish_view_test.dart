import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/exercise_tracking_mode.dart';
import 'package:workout_tracker/screens/log/widgets/finish_view.dart';
import 'package:workout_tracker/theme/app_theme.dart';

const _bench = FinishSet(
  mode: ExerciseTrackingMode.weightedReps,
  weightKg: 82.5,
  reps: 8,
);

const _exercises = [
  FinishExercise(
    name: 'Overhead Press',
    topSet: FinishSet(
      mode: ExerciseTrackingMode.weightedReps,
      weightKg: 50,
      reps: 8,
    ),
    change: FinishChange.weight(0),
  ),
  FinishExercise(
    name: 'Bench Press',
    topSet: _bench,
    change: FinishChange.weight(2.5),
  ),
  FinishExercise(
    name: 'Tricep Pushdowns',
    topSet: FinishSet(
      mode: ExerciseTrackingMode.weightedReps,
      weightKg: 35,
      reps: 12,
    ),
    change: FinishChange.reps(1),
  ),
  FinishExercise(
    name: 'Pull-Ups',
    topSet: FinishSet(mode: ExerciseTrackingMode.bodyweightReps, reps: 10),
    change: FinishChange.reps(-2),
  ),
  FinishExercise(
    name: 'Plank',
    topSet: FinishSet(mode: ExerciseTrackingMode.timed, durationSeconds: 48),
    change: FinishChange.seconds(3),
  ),
];

void main() {
  late int backs;
  late int saves;

  setUp(() {
    backs = 0;
    saves = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double? volumeChangePercent = 6.2,
    List<FinishBest> bests = const [],
    List<FinishExercise> exercises = _exercises,
    Widget? rir,
    bool saving = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: Scaffold(
          body: FinishView(
            workoutName: 'Push day A',
            detail: 'week 3',
            elapsed: const Duration(minutes: 52, seconds: 40),
            sets: 15,
            volumeKg: 4900,
            volumeChangePercent: volumeChangePercent,
            newBests: bests,
            exercises: exercises,
            rir: rir,
            saving: saving,
            onBack: () => backs++,
            onSave: () => saves++,
          ),
        ),
      ),
    );
    // Past the count-up and the fades (no settle: "Saving…" spins).
    await tester.pump(FinishView.revealDuration);
  }

  testWidgets('shows the stats, volume change and exercise rows', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Push day A · week 3'), findsOneWidget);
    expect(find.text('Workout done'), findsOneWidget);
    expect(find.text('52:40'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('4.9 t'), findsOneWidget);
    expect(find.text('▲ 6.2% volume on your last Push day A'), findsOneWidget);
    expect(find.text('Top set 82.5 kg × 8'), findsOneWidget);
    expect(find.text('Same as last time'), findsOneWidget);
    expect(find.text('▲ 2.5 kg'), findsOneWidget);
    expect(find.text('▲ 1 rep'), findsOneWidget);
    expect(find.text('Top set 10 reps'), findsOneWidget);
    expect(find.text('▼ 2 reps'), findsOneWidget);
    expect(find.text('Longest hold 0:48'), findsOneWidget);
    expect(find.text('▲ 0:03'), findsOneWidget);
    expect(find.textContaining('new best'), findsNothing);

    // Increases in green; a drop in muted ink, never red.
    final colors = AppColors.session;
    expect(
      tester.widget<Text>(find.text('▲ 2.5 kg')).style!.color,
      colors.success,
    );
    expect(
      tester.widget<Text>(find.text('▼ 2 reps')).style!.color,
      FloodColors.ground.muted,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a single new best is one gold line', (tester) async {
    await pump(
      tester,
      bests: const [FinishBest(exerciseName: 'Bench Press', set: _bench)],
    );

    final line = find.text('1 new best · Bench Press 82.5 kg × 8');
    expect(line, findsOneWidget);
    expect(tester.widget<Text>(line).style!.color, AppColors.session.gold);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('several new bests get a count and a line each', (tester) async {
    await pump(
      tester,
      bests: const [
        FinishBest(exerciseName: 'Bench Press', set: _bench),
        FinishBest(
          exerciseName: 'Plank',
          set: FinishSet(mode: ExerciseTrackingMode.timed, durationSeconds: 52),
        ),
      ],
    );

    expect(find.text('2 new bests'), findsOneWidget);
    expect(find.text('Bench Press 82.5 kg × 8'), findsOneWidget);
    expect(find.text('Plank 0:52'), findsOneWidget);
  });

  testWidgets('a missing previous session shows no comparison', (tester) async {
    await pump(
      tester,
      volumeChangePercent: null,
      exercises: const [
        FinishExercise(name: 'Bench Press', topSet: _bench),
        FinishExercise(
          name: 'Plank',
          topSet: FinishSet(
            mode: ExerciseTrackingMode.timed,
            durationSeconds: 48,
          ),
        ),
      ],
    );

    expect(find.textContaining('volume on your last'), findsNothing);
    expect(find.textContaining('Same volume'), findsNothing);
    expect(find.text('First time'), findsNWidgets(2));
    expect(find.textContaining('▲'), findsNothing);
    expect(find.textContaining('▼'), findsNothing);
    expect(find.text('Top set 82.5 kg × 8'), findsOneWidget);
  });

  testWidgets('a volume drop is muted, an unchanged volume says so', (
    tester,
  ) async {
    await pump(tester, volumeChangePercent: -3.14);
    final drop = find.text('▼ 3.1% volume on your last Push day A');
    expect(drop, findsOneWidget);
    expect(tester.widget<Text>(drop).style!.color, FloodColors.ground.muted);

    await pump(tester, volumeChangePercent: 0.01);
    expect(find.text('Same volume as your last Push day A'), findsOneWidget);
  });

  testWidgets('the RIR slot is shown when given', (tester) async {
    await pump(tester, rir: const Text('RIR slot'));
    expect(find.text('RIR slot'), findsOneWidget);
  });

  testWidgets('Back and Save fire their callbacks', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Back to the workout'));
    await tester.tap(find.text('Save workout'));
    await tester.pump();

    expect(backs, 1);
    expect(saves, 1);
  });

  testWidgets('saving shows a saving state and disables both buttons', (
    tester,
  ) async {
    await pump(tester, saving: true);

    expect(find.text('Save workout'), findsNothing);
    expect(find.text('Saving…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Saving…'));
    await tester.tap(find.text('Back to the workout'));
    await tester.pump();

    expect(saves, 0);
    expect(backs, 0);
  });

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets('a long workout scrolls without overflow at '
        '${size.width.toInt()} × ${size.height.toInt()}', (tester) async {
      final many = [
        for (var i = 0; i < 14; i++)
          FinishExercise(
            name: 'A very long exercise name number $i with a variation',
            topSet: const FinishSet(
              mode: ExerciseTrackingMode.weightedReps,
              weightKg: 142.5,
              reps: 12,
            ),
            change: const FinishChange.weight(12.5),
          ),
      ];
      await pump(
        tester,
        size: size,
        exercises: many,
        rir: const SizedBox(height: 56, child: Text('RIR slot')),
        bests: const [
          FinishBest(exerciseName: 'Bench Press', set: _bench),
          FinishBest(exerciseName: 'Overhead Press', set: _bench),
        ],
      );
      expect(tester.takeException(), isNull);

      // The buttons stay on screen; the last row is reached by scrolling.
      final save = tester.getRect(find.text('Save workout'));
      expect(save.bottom, lessThanOrEqualTo(size.height));
      final last = find.text(many.last.name);
      await tester.scrollUntilVisible(
        last,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(last).bottom,
        lessThan(tester.getRect(find.text('Back to the workout')).top),
      );
    });
  }

  test('formatters', () {
    expect(formatFinishKg(82.5), '82.5');
    expect(formatFinishKg(50), '50');
    expect(formatFinishKg(1.25), '1.25');
    expect(formatFinishClock(48), '0:48');
    expect(formatFinishClock(3900), '1:05:00');
    expect(formatFinishVolume(4900), '4.9 t');
    expect(formatFinishVolume(850), '850 kg');
    expect(const FinishChange.weight(-2.5).label, '▼ 2.5 kg');
  });
}
