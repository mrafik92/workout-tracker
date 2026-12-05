import 'dart:math' as math;

import 'common.dart';

/// Shoulders: presses, raises, rows to the chin, face pulls, rear flys.
final Map<String, ExerciseMotion> shoulderMotions = {
  'overhead_press': overheadPress(),
  'db_shoulder_press': seatedDbPress(),
  'neutral_grip_db_shoulder_press': seatedDbPress(neutral: true),
  'single_arm_db_shoulder_press': singleArmDbPress(),
  'single_arm_landmine_press': landminePress(),
  'smith_machine_shoulder_press': seatedBarPress(smith: true),
  'machine_shoulder_press': seatedBarPress(smith: false),
  'arnold_press': arnoldPress(),
  'db_front_raises': frontRaise(),
  'cable_front_raises': frontRaise(cableGrip: true),
  'battle_ropes': battleRopes(),
  'db_lateral_raises': lateralRaise(),
  'cable_lateral_raises': cableLateralRaise(),
  'machine_lateral_raises': machineLateralRaise(),
  'upright_rows': uprightRow(),
  'wide_grip_upright_rows': uprightRow(wide: true),
  'face_pulls': facePull(),
  'reverse_flys': reverseFly(),
  'reverse_pec_deck': reversePecDeck(),
  'cable_rear_delt_flys': cableRearDeltFly(),
};

const _seatedLegs = Limb(0, 95, s: 10, s2: 4);

ExerciseMotion overheadPress() {
  const rack = Pose.sym(
    arms: Limb(62, -100, s: 22, s2: -6),
    legs: Limb(90, 90, s: 6),
  );
  const lockout = Pose.sym(
    arms: Limb(-92, -90, s: 12, s2: 2),
    legs: Limb(90, 90, s: 6),
  );
  return const ExerciseMotion(
    poses: [rack, lockout],
    anchorAt: standAt,
    props: [floor, barbell],
    view: 22,
  );
}

ExerciseMotion seatedDbPress({bool neutral = false}) {
  final down = Pose.sym(
    torso: -92,
    arms: neutral
        ? const Limb(64, -96, s: 30, s2: -4)
        : const Limb(92, -90, s: 80),
    legs: _seatedLegs,
  );
  const up = Pose.sym(
    torso: -92,
    arms: Limb(-90, -90, s: 14, s2: -2),
    legs: _seatedLegs,
  );
  return ExerciseMotion(
    poses: [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -92),
      ...(neutral ? hammerDumbbells : dumbbells),
    ],
    view: neutral ? 30 : -52,
    tilt: 6,
  );
}

ExerciseMotion singleArmDbPress() {
  const down = Pose(
    rightArm: Limb(92, -90, s: 78),
    leftArm: Limb(120, 30, s: 40, s2: -40),
    leftLeg: Limb(90, 90, s: 6),
    rightLeg: Limb(90, 90, s: 6),
  );
  final up = down.copyWith(rightArm: const Limb(-90, -90, s: 12), lean: -4);
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: const [floor, DumbbellProp(rHand)],
    view: -52,
  );
}

ExerciseMotion landminePress() {
  const legs = Pose(leftLeg: Limb(72, 98, s: 6), rightLeg: Limb(108, 86, s: 6));
  final down = legs.copyWith(
    torso: -80,
    rightArm: const Limb(70, -112, s: 18, s2: -14),
    leftArm: const Limb(80, 60, s: 6),
  );
  final up = down.copyWith(rightArm: const Limb(-48, -50, s: 2));
  const pivot = Vec3(-1.0, 0.03, 0);
  Vec3 end(Skeleton s) => s.rHand + (s.rHand - pivot).unit * 0.1;
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [
      floor,
      LineProp((_) => pivot, end),
      DiscProp(end, radius: 0.1, facingForward: true),
    ],
    view: 26,
  );
}

ExerciseMotion seatedBarPress({required bool smith}) {
  const down = Pose.sym(
    torso: -92,
    arms: Limb(70, -96, s: 46, s2: -6),
    legs: _seatedLegs,
  );
  const up = Pose.sym(
    torso: -92,
    arms: Limb(-90, -90, s: 14, s2: 2),
    legs: _seatedLegs,
  );
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -92),
      if (smith) ...[
        ...smithRails(x: 0.12, height: 2.0),
        barbell,
      ] else ...[
        LineProp((s) => s.lHand, (s) => s.lHand + const Vec3(0, -0.1, 0)),
        LineProp((s) => s.rHand, (s) => s.rHand + const Vec3(0, -0.1, 0)),
        BeamProp(at(-0.25, 0.4, -0.5), at(-0.25, 1.9, -0.5)),
        BeamProp(at(-0.25, 0.4, 0.5), at(-0.25, 1.9, 0.5)),
      ],
    ],
    view: smith ? 24 : 30,
  );
}

ExerciseMotion arnoldPress() {
  const front = Pose.sym(
    torso: -92,
    arms: Limb(70, -92, s: 4, s2: -2),
    legs: _seatedLegs,
  );
  const out = Pose.sym(
    torso: -92,
    arms: Limb(92, -90, s: 78),
    legs: _seatedLegs,
  );
  const up = Pose.sym(
    torso: -92,
    arms: Limb(-90, -90, s: 14, s2: -2),
    legs: _seatedLegs,
  );
  return ExerciseMotion(
    poses: const [front, out, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat(backAngle: -92), ...dumbbells],
    view: -48,
    tilt: 6,
    periodMs: 3200,
  );
}

ExerciseMotion frontRaise({bool cableGrip = false}) {
  const down = Pose.sym(arms: Limb(86, 86, s: 6), legs: Limb(90, 90, s: 6));
  const up = Pose.sym(arms: Limb(-4, -4, s: 6), legs: Limb(90, 90, s: 6));
  return ExerciseMotion(
    poses: const [down, up],
    anchorAt: standAt,
    props: [floor, if (cableGrip) ...cable(at(-0.35, 0.1)) else ...dumbbells],
    view: 24,
  );
}

ExerciseMotion battleRopes() {
  const legs = Limb(60, 116, s: 14, s2: 6);
  const a = Pose(
    torso: -70,
    leftLeg: legs,
    rightLeg: legs,
    rightArm: Limb(40, 4, s: 10),
    leftArm: Limb(80, 60, s: 10),
  );
  final b = a.copyWith(leftArm: a.rightArm, rightArm: a.leftArm);
  return ExerciseMotion(
    poses: [a, b],
    loop: MotionLoop.cycle,
    anchorAt: standAt,
    props: [
      floor,
      CurveProp(
        (s, t) => _wave(const Vec3(1.7, 0.04, -0.15), s.lHand, t + 0.5),
      ),
      CurveProp((s, t) => _wave(const Vec3(1.7, 0.04, 0.15), s.rHand, t)),
    ],
    view: 26,
    periodMs: 700,
  );
}

/// A battle rope from its floor anchor to a fist, with waves running away
/// from the hand that grow toward it.
List<Vec3> _wave(Vec3 anchor, Vec3 hand, double t) {
  const n = 24;
  return [
    for (var i = 0; i <= n; i++)
      () {
        final u = i / n;
        final amp = 0.015 + 0.13 * math.pow(u, 1.6);
        final y = amp * math.sin(2 * math.pi * (2.2 * u + t));
        // Ease the last stretch into the fist so it stays in the hand.
        final pin = u > 0.92 ? (1 - u) / 0.08 : 1.0;
        return Vec3.lerp(anchor, hand, u) + Vec3(0, y * pin, 0);
      }(),
  ];
}

ExerciseMotion lateralRaise() {
  const down = Pose.sym(arms: Limb(90, 90, s: 12, s2: 14));
  const up = Pose.sym(arms: Limb(90, 90, s: 86, s2: 80));
  return const ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [floor, ...hammerDumbbells],
    view: -62,
    tilt: 6,
  );
}

ExerciseMotion cableLateralRaise() {
  const down = Pose(
    rightArm: Limb(90, 90, s: -12, s2: -14),
    leftArm: Limb(60, 20, s: -30, s2: -20),
    lean: -4,
  );
  final up = down.copyWith(rightArm: const Limb(90, 90, s: 84, s2: 78));
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [
      floor,
      CableProp(at(0.05, 0.12, -0.4), rHand),
      BeamProp(at(0.05, 0, -0.4), at(0.05, 2.0, -0.4)),
    ],
    view: -64,
    tilt: 6,
  );
}

ExerciseMotion machineLateralRaise() {
  const down = Pose.sym(torso: -90, arms: Limb(90, 0, s: 8), legs: _seatedLegs);
  const up = Pose.sym(torso: -90, arms: Limb(90, 0, s: 84), legs: _seatedLegs);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat()],
    view: -58,
    tilt: 8,
  );
}

ExerciseMotion uprightRow({bool wide = false}) {
  final down = Pose.sym(
    arms: Limb(90, 90, s: wide ? 14 : 5, s2: wide ? 4 : -2),
  );
  final up = Pose.sym(
    arms: Limb(90, 90, s: 80, s2: wide ? -38 : -62),
    shrug: 0.3,
  );
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [floor, wide ? barbell : emptyBar],
    view: -44,
    tilt: 4,
  );
}

ExerciseMotion facePull() {
  const legs = Limb(90, 90, s: 8);
  const reach = Pose.sym(torso: -94, arms: Limb(-6, -6, s: 4), legs: legs);
  const pulled = Pose.sym(
    torso: -96,
    arms: Limb(180, -64, s: 70, s2: -14),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [reach, pulled],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(1.1, 1.55), grip: Grip.rope),
    ],
    view: -38,
    tilt: 6,
  );
}

ExerciseMotion reverseFly() {
  const legs = Limb(78, 100, s: 6);
  const hang = Pose.sym(
    torso: -10,
    arms: Limb(90, 90, s: 6, s2: 4),
    legs: legs,
    neck: -16,
  );
  const up = Pose.sym(
    torso: -10,
    arms: Limb(90, 90, s: 84, s2: 78),
    legs: legs,
    neck: -16,
  );
  return const ExerciseMotion(
    poses: [hang, up],
    anchorAt: standAt,
    props: [floor, ...hammerDumbbells],
    view: -48,
    tilt: 14,
  );
}

ExerciseMotion reversePecDeck() {
  const reach = Pose.sym(torso: -88, arms: Limb(0, 0, s: 6), legs: _seatedLegs);
  const out = Pose.sym(torso: -88, arms: Limb(0, 0, s: 88), legs: _seatedLegs);
  return ExerciseMotion(
    poses: const [reach, out],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(),
      padAlong(const Vec3(0.2, 0.62, 0), -90, 0.5, halfWidth: 0.12),
    ],
    view: -56,
    tilt: 8,
  );
}

ExerciseMotion cableRearDeltFly() {
  const legs = Limb(90, 90, s: 8);
  const crossed = Pose.sym(arms: Limb(0, 0, s: -18), legs: legs);
  const out = Pose.sym(arms: Limb(0, 0, s: 86), legs: legs);
  return ExerciseMotion(
    poses: const [crossed, out],
    anchorAt: standAt,
    props: [
      floor,
      CableProp(at(0.95, 1.42, 0.6), lHand),
      CableProp(at(0.95, 1.42, -0.6), rHand),
    ],
    view: -52,
    tilt: 6,
  );
}
