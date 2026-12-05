import 'dart:math' as math;

import 'common.dart';

/// Cardio machines and conditioning: steady cycles, not reps.
final Map<String, ExerciseMotion> cardioMotions = {
  'treadmill_run': run(),
  'rowing_machine': rower(),
  'jump_rope': jumpRope(),
  'assault_bike': bike(arms: true),
  'stairmaster': stairs(),
  'cycling': bike(),
  'elliptical': elliptical(),
  'skierg': skiErg(),
};

ExerciseMotion run() {
  const a = Pose(
    torso: -84,
    rightLeg: Limb(55, 112, s: 3),
    leftLeg: Limb(118, 168, s: 3),
    rightArm: Limb(124, 30, s: 6),
    leftArm: Limb(58, -30, s: 6),
    rightFoot: 10,
    leftFoot: 80,
  );
  return ExerciseMotion(
    poses: [a, a.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.95, 0),
    props: [
      const BoxProp(Vec3(0.05, 0.1, 0), Vec3(0.75, 0.04, 0.3)),
      BeamProp(at(0.75, 0.12, -0.3), at(0.75, 1.15, -0.3)),
      BeamProp(at(0.75, 0.12, 0.3), at(0.75, 1.15, 0.3)),
      const BoxProp(Vec3(0.75, 1.2, 0), Vec3(0.04, 0.06, 0.32)),
    ],
    view: 20,
    periodMs: 760,
  );
}

ExerciseMotion rower() {
  const catchPose = Pose.sym(
    torso: -58,
    legs: Limb(-58, 52, s: 10),
    foot: -60,
    arms: Limb(6, 6, s: 8),
  );
  const finish = Pose.sym(
    torso: -110,
    legs: Limb(-6, -2, s: 6),
    foot: -80,
    arms: Limb(160, 6, s: 18),
  );
  return ExerciseMotion(
    poses: const [catchPose, finish],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.feet,
    anchorAt: const Vec3(0.95, 0.3, 0),
    props: [
      floor,
      const BoxProp(Vec3(0.3, 0.2, 0), Vec3(0.85, 0.03, 0.08)),
      BeamProp(
        (s) => s.pelvis - const Vec3(0, 0.05, 0),
        (s) => s.pelvis - const Vec3(0, 0.12, 0),
        width: 0.1,
      ),
      const BoxProp(Vec3(1.2, 0.45, 0), Vec3(0.1, 0.25, 0.12)),
      CableProp(at(1.15, 0.5), hands, handleWidth: 0.22),
    ],
    view: 20,
    periodMs: 2200,
  );
}

ExerciseMotion jumpRope() {
  const down = Pose.sym(
    arms: Limb(100, 40, s: 22),
    legs: Limb(86, 96, s: 4),
    foot: 10,
  );
  const up = Pose.sym(
    arms: Limb(100, 30, s: 22),
    legs: Limb(90, 90, s: 4),
    foot: 48,
  );
  return ExerciseMotion(
    poses: const [down, up],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.toes,
    anchorAt: const Vec3(0.1, 0.01, 0),
    props: [floor, CurveProp(_jumpRope)],
    view: 38,
    // Looking down a little more so the loop reads as a loop when it
    // swings level with the hands.
    tilt: 20,
    periodMs: 600,
  );
}

/// The rope turning forward over the head once per loop, passing under the
/// feet at mid-loop when the athlete is up on the toes.
List<Vec3> _jumpRope(Skeleton s, double t) {
  final phi = 2 * math.pi * (t - 0.5);
  final dir = Vec3(-math.sin(phi), -math.cos(phi), 0);
  // Reaches the floor at the bottom and swings higher over the head.
  final reach = s.hands.y * (1 + 0.2 * (1 - math.cos(phi)) / 2) + 0.01;
  const n = 18;
  return [
    for (var i = 0; i <= n; i++)
      () {
        final u = i / n;
        final base = Vec3.lerp(s.lHand, s.rHand, u);
        final bow = math.pow(math.sin(math.pi * u), 0.55).toDouble();
        final flare = Vec3(0, 0, 0.12 * math.cos(math.pi * u) * -bow);
        return base + dir * (reach * bow) + flare;
      }(),
  ];
}

/// A seated pedal stroke in four positions; the other leg is half a turn
/// behind.
List<Pose> _pedalPoses({
  required double torso,
  required Limb Function(int) arm,
}) {
  const legs = [
    Limb(-30, 60, s: 6), // top
    Limb(10, 70, s: 6), // front
    Limb(50, 85, s: 6), // bottom
    Limb(10, 110, s: 6), // back
  ];
  return [
    for (var i = 0; i < 4; i++)
      Pose(
        torso: torso,
        rightLeg: legs[i],
        leftLeg: legs[(i + 2) % 4],
        rightArm: arm(i),
        leftArm: arm((i + 2) % 4),
        rightFoot: 10,
        leftFoot: 10,
      ),
  ];
}

ExerciseMotion bike({bool arms = false}) {
  return ExerciseMotion(
    poses: _pedalPoses(
      torso: arms ? -76 : -50,
      arm: arms
          ? (i) => [
              const Limb(40, -20, s: 8),
              const Limb(20, -10, s: 8),
              const Limb(80, 0, s: 8),
              const Limb(60, -30, s: 8),
            ][i]
          : (_) => const Limb(70, 40, s: 10),
    ),
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.98, 0),
    props: [
      floor,
      BeamProp(at(0, 0.92), at(0.3, 0.3), width: 0.04),
      BeamProp(at(0.3, 0.3), at(0.72, 1.05), width: 0.04),
      const WheelProp(_crank, radius: 0.17),
      if (arms) ...[
        LineProp(lHand, at(0.62, 0.55, -0.2)),
        LineProp(rHand, at(0.62, 0.55, 0.2)),
      ],
    ],
    view: 20,
    periodMs: 1100,
  );
}

Vec3 _crank(Skeleton s) => const Vec3(0.3, 0.3, 0);

ExerciseMotion stairs() {
  const a = Pose(
    torso: -84,
    rightLeg: Limb(30, 112, s: 6),
    leftLeg: Limb(92, 92, s: 6),
    leftArm: Limb(40, -10, s: 10),
    rightArm: Limb(40, -10, s: 10),
  );
  return ExerciseMotion(
    poses: [a, a.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 1.2, 0),
    props: [
      floor,
      for (var i = 0; i < 4; i++)
        BoxProp(
          Vec3(0.3 - i * 0.24, 0.1 + i * 0.15, 0),
          const Vec3(0.13, 0.02, 0.28),
        ),
      BeamProp(at(0.45, 0.2, -0.32), at(0.45, 1.25, -0.32)),
      BeamProp(at(0.45, 0.2, 0.32), at(0.45, 1.25, 0.32)),
    ],
    view: 22,
    periodMs: 1200,
  );
}

ExerciseMotion elliptical() {
  const a = Pose(
    torso: -88,
    rightLeg: Limb(64, 104, s: 6),
    leftLeg: Limb(108, 96, s: 6),
    rightArm: Limb(120, -20, s: 8),
    leftArm: Limb(50, -40, s: 8),
    leftFoot: 10,
  );
  return ExerciseMotion(
    poses: [a, a.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 1.15, 0),
    props: [
      floor,
      const BoxProp(Vec3(0, 0.04, 0), Vec3(0.75, 0.03, 0.2)),
      LineProp(lHand, at(0.55, 0.4, -0.25)),
      LineProp(rHand, at(0.55, 0.4, 0.25)),
    ],
    view: 22,
    periodMs: 1500,
  );
}

ExerciseMotion skiErg() {
  const up = Pose.sym(arms: Limb(-70, -70, s: 14), legs: Limb(90, 90, s: 6));
  const down = Pose.sym(
    torso: -30,
    arms: Limb(110, 110, s: 10),
    legs: Limb(70, 110, s: 6),
  );
  return ExerciseMotion(
    poses: const [up, down],
    loop: MotionLoop.cycle,
    anchorAt: standAt,
    props: [
      floor,
      const BoxProp(Vec3(0.75, 1.05, 0), Vec3(0.08, 1.05, 0.14)),
      CableProp(at(0.7, 2.1, -0.08), lHand),
      CableProp(at(0.7, 2.1, 0.08), rHand),
    ],
    view: 22,
    periodMs: 1600,
  );
}
