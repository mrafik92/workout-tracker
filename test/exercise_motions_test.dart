import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/exercise_motions.dart';
import 'package:workout_tracker/data/global_exercise_catalog.dart';
import 'package:workout_tracker/models/exercise_motion.dart';
import 'package:workout_tracker/widgets/ui/motion_figure.dart';

void main() {
  test('every global catalog exercise has a figure', () {
    final missing = [
      for (final seed in kGlobalExerciseCatalog)
        if (motionForKey(seed.key) == null) seed.key,
    ];
    expect(missing, isEmpty);
  });

  test('custom exercises (no canonical key) have no figure', () {
    expect(motionForKey(null), isNull);
    expect(motionForKey('not_in_catalog'), isNull);
  });

  test('target limbs follow the primary muscles', () {
    expect(motionForKey('bench_press')!.target, {BodyPart.torso});
    expect(motionForKey('db_curls')!.target, {BodyPart.upperArms});
    expect(motionForKey('back_squats')!.target, {BodyPart.thighs});
    expect(motionForKey('standing_calf_raises')!.target, {BodyPart.shins});
    expect(motionForKey('treadmill_run')!.target, isEmpty);
  });

  group('every figure solves to a sane body', () {
    for (final entry in exerciseMotions.entries) {
      test(entry.key, () {
        final m = entry.value;
        expect(m.poses, isNotEmpty);
        expect(m.periodMs, greaterThan(0));
        for (var i = 0; i <= 24; i++) {
          final s = m.skeletonAt(i / 24);
          final points = [
            s.pelvis,
            s.neck,
            s.head,
            s.lShoulder,
            s.rShoulder,
            s.lHip,
            s.rHip,
            s.lElbow,
            s.rElbow,
            s.lHand,
            s.rHand,
            s.lKnee,
            s.rKnee,
            s.lAnkle,
            s.rAnkle,
            s.lToe,
            s.rToe,
          ];
          for (final p in points) {
            expect(p.x.isFinite && p.y.isFinite && p.z.isFinite, isTrue);
          }
          // Bones keep their length, whether posed or reached.
          for (final side in Side.values) {
            expect(
              (s.elbow(side) - s.shoulder(side)).length,
              closeTo(Body.upperArm, 1e-6),
            );
            expect(
              (s.hand(side) - s.elbow(side)).length,
              closeTo(Body.forearm, 1e-6),
            );
            expect(
              (s.knee(side) - s.hip(side)).length,
              closeTo(Body.thigh, 1e-6),
            );
            expect(
              (s.ankle(side) - s.knee(side)).length,
              closeTo(Body.shin, 1e-6),
            );
          }
          // Nothing sinks through the floor.
          for (final p in points) {
            expect(p.y, greaterThan(-0.08), reason: 'phase ${i / 24}');
          }
        }
        final b = MotionLayout.of(m).bounds;
        expect(b.width.isFinite && b.height.isFinite, isTrue);
        expect(b.width, greaterThan(0));
      });
    }
  });

  test('rep loops start and end on the first pose', () {
    final m = motionForKey('bench_press')!;
    final a = m.skeletonAt(0), b = m.skeletonAt(0.999);
    expect((a.hands - b.hands).length, lessThan(1e-6));
  });
}
