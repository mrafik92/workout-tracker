import 'back.dart' show pullUp;
import 'chest.dart' show Tool, toolProps;
import 'common.dart';

/// Arms: triceps extensions and pushdowns, curls, wrist work, hanging.
final Map<String, ExerciseMotion> armMotions = {
  'tricep_pushdowns': pushdown(Grip.bar),
  'rope_tricep_pushdowns': pushdown(Grip.rope),
  'straight_bar_tricep_pushdowns': pushdown(Grip.bar),
  'v_bar_tricep_pushdowns': pushdown(Grip.vBar),
  'ez_bar_tricep_pushdowns': pushdown(Grip.bar),
  'reverse_grip_tricep_pushdowns': pushdown(Grip.bar),
  'single_arm_tricep_pushdowns': pushdown(Grip.single),
  'skull_crushers': skullCrusher(),
  'overhead_db_tricep_extensions': overheadDbExtension(),
  'overhead_cable_tricep_extensions': overheadCableExtension(Grip.rope),
  'rope_overhead_cable_tricep_extensions': overheadCableExtension(Grip.rope),
  'straight_bar_overhead_cable_tricep_extensions': overheadCableExtension(
    Grip.bar,
  ),
  'v_bar_overhead_cable_tricep_extensions': overheadCableExtension(Grip.vBar),
  'ez_bar_overhead_cable_tricep_extensions': overheadCableExtension(Grip.bar),
  'single_arm_overhead_cable_tricep_extensions': overheadCableExtension(
    Grip.single,
  ),
  'db_tricep_kickbacks': kickback(),
  'bench_dips': benchDips(),
  'bb_curls': standingCurl(Tool.barbell),
  'ez_bar_curls': standingCurl(Tool.ezBar),
  'wide_grip_ez_bar_curls': standingCurl(Tool.ezBar, width: 1.6),
  'close_grip_ez_bar_curls': standingCurl(Tool.ezBar, width: 0.5),
  'db_curls': standingCurl(Tool.dumbbell),
  'incline_db_curls': inclineCurl(),
  'hammer_curls': standingCurl(Tool.hammer),
  'preacher_curls': preacherCurl(),
  'cable_curls': cableCurl(Grip.bar),
  'rope_cable_hammer_curls': cableCurl(Grip.rope),
  'straight_bar_cable_curls': cableCurl(Grip.bar),
  'ez_bar_cable_curls': cableCurl(Grip.bar),
  'single_arm_cable_curls': cableCurl(Grip.single),
  'bayesian_cable_curls': bayesianCurl(),
  'spider_curls': spiderCurl(),
  'concentration_curls': concentrationCurl(),
  'reverse_curls': standingCurl(Tool.barbell),
  'wrist_curls': wristCurl(),
  'reverse_wrist_curls': wristCurl(),
  'dead_hang': pullUp().copyWith(
    poses: [
      const Pose.sym(
        torso: -88,
        arms: Limb(-90, -90, s: 18, s2: 5),
        legs: Limb(96, 110, s: 3),
      ),
      const Pose.sym(
        torso: -90,
        arms: Limb(-90, -90, s: 18, s2: 5),
        legs: Limb(94, 104, s: 3),
      ),
    ],
    loop: MotionLoop.hold,
    periodMs: 3600,
  ),
};

const _stand = Limb(90, 90, s: 6);
const _seatedLegs = Limb(0, 95, s: 10, s2: 4);

// ─── Triceps ──────────────────────────────────────────────────────────────────

ExerciseMotion pushdown(Grip grip) {
  final single = grip == Grip.single;
  final rope = grip == Grip.rope;
  // A rope starts with the fists together and splits them past the hips.
  final up = Pose.sym(
    torso: -84,
    arms: Limb(98, -28, s: 4, s2: rope ? -16 : -4),
    legs: _stand,
  );
  final down = Pose.sym(
    torso: -84,
    arms: Limb(98, 90, s: 4, s2: rope ? 18 : 2),
    legs: _stand,
  );
  return ExerciseMotion(
    poses: single
        ? [
            up.copyWith(leftArm: const Limb(92, 80, s: 8)),
            down.copyWith(leftArm: const Limb(92, 80, s: 8)),
          ]
        : [up, down],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(0.4, 1.95), grip: grip, single: single ? Side.right : null),
    ],
    view: 20,
  );
}

ExerciseMotion skullCrusher() {
  const legs = Limb(8, 96, s: 14, s2: 10);
  const top = Pose.sym(torso: 180, arms: Limb(-100, -100, s: 6), legs: legs);
  const bottom = Pose.sym(torso: 180, arms: Limb(-112, 152, s: 6), legs: legs);
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.pelvis,
    anchorAt: benchAt,
    props: [const FloorProp(-0.02), ...flatBench(), ...toolProps(Tool.ezBar)],
    view: 22,
    tilt: 12,
  );
}

ExerciseMotion overheadDbExtension() {
  const down = Pose.sym(
    torso: -92,
    arms: Limb(-96, 102, s: 6, s2: -4),
    legs: _seatedLegs,
  );
  const up = Pose.sym(
    torso: -92,
    arms: Limb(-94, -92, s: 6, s2: -4),
    legs: _seatedLegs,
  );
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -92),
      const DumbbellProp(hands, neutral: true, size: 1.3),
    ],
    view: 24,
  );
}

ExerciseMotion overheadCableExtension(Grip grip) {
  final single = grip == Grip.single;
  const legs = Pose(
    leftLeg: Limb(108, 84, s: 6),
    rightLeg: Limb(66, 102, s: 6),
  );
  final down = legs.copyWith(
    torso: -62,
    arms: const Limb(-60, 150, s: 6, s2: -4),
  );
  final up = legs.copyWith(
    torso: -62,
    arms: const Limb(-58, -50, s: 6, s2: -2),
  );
  return ExerciseMotion(
    poses: single
        ? [
            down.copyWith(leftArm: const Limb(80, 60, s: 8)),
            up.copyWith(leftArm: const Limb(80, 60, s: 8)),
          ]
        : [down, up],
    anchorAt: standAt,
    props: [
      floor,
      // A pulley about shoulder-high behind: the cable clears the head at
      // lockout.
      ...cable(at(-0.75, 1.2), grip: grip, single: single ? Side.right : null),
    ],
    view: 22,
  );
}

ExerciseMotion kickback() {
  const legs = Limb(76, 102, s: 6);
  const bent = Pose.sym(
    torso: -18,
    arms: Limb(172, 92, s: 4),
    legs: legs,
    neck: -14,
  );
  const out = Pose.sym(
    torso: -18,
    arms: Limb(172, 176, s: 4),
    legs: legs,
    neck: -14,
  );
  return const ExerciseMotion(
    poses: [bent, out],
    anchorAt: standAt,
    props: [floor, ...hammerDumbbells],
    view: 18,
  );
}

ExerciseMotion benchDips() {
  const top = Pose.sym(
    torso: -86,
    arms: Limb(104, 100, s: 10),
    legs: Limb(22, 34, s: 6),
  );
  const bottom = Pose.sym(
    torso: -80,
    arms: Limb(174, 72, s: 18),
    legs: Limb(40, 70, s: 6),
  );
  final base = ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.hands,
    anchorAt: const Vec3(0, 0.46, 0),
    props: [floor, ...flatBench(x0: -0.95, x1: 0.05, top: 0.44)],
    view: 24,
  );
  final s0 = base.skeletonAt(0);
  final x = s0.ankles.x;
  return base.copyWith(
    feet: Reach(
      (side) =>
          (_) => Vec3(x, ankleY, 0.12 * side.sign),
      pole: const Vec3(1, 1, 0.1),
    ),
  );
}

// ─── Curls ────────────────────────────────────────────────────────────────────

ExerciseMotion standingCurl(Tool tool, {double width = 1}) {
  final s = tool == Tool.dumbbell || tool == Tool.hammer ? 8.0 : 8 * width;
  final down = Pose.sym(
    arms: Limb(88, 88, s: s, s2: s * 0.6),
    legs: _stand,
  );
  final up = Pose.sym(
    arms: Limb(82, -62, s: s, s2: s * 0.4),
    legs: _stand,
  );
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [floor, ...toolProps(tool)],
    view: 28,
  );
}

ExerciseMotion cableCurl(Grip grip) {
  final single = grip == Grip.single;
  const down = Pose.sym(arms: Limb(86, 82, s: 6), legs: _stand);
  const up = Pose.sym(arms: Limb(80, -64, s: 6), legs: _stand);
  return ExerciseMotion(
    poses: single
        ? [
            down.copyWith(leftArm: const Limb(92, 80, s: 8)),
            up.copyWith(leftArm: const Limb(92, 80, s: 8)),
          ]
        : const [down, up],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(0.55, 0.1), grip: grip, single: single ? Side.right : null),
    ],
    view: 24,
  );
}

ExerciseMotion bayesianCurl() {
  const legs = Pose(
    leftLeg: Limb(76, 100, s: 6),
    rightLeg: Limb(108, 86, s: 6),
  );
  final down = legs.copyWith(
    torso: -84,
    rightArm: const Limb(118, 118, s: 6),
    leftArm: const Limb(80, 60, s: 6),
  );
  final up = down.copyWith(rightArm: const Limb(116, -40, s: 6));
  return ExerciseMotion(
    poses: [down, up],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(-0.75, 0.15), single: Side.right),
    ],
    view: 20,
  );
}

ExerciseMotion inclineCurl() {
  const legs = Limb(8, 96, s: 14, s2: 10);
  const down = Pose.sym(torso: 225, arms: Limb(96, 96, s: 6), legs: legs);
  const up = Pose.sym(torso: 225, arms: Limb(96, -50, s: 6), legs: legs);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      const FloorProp(-0.02),
      ...inclineBench(45, pelvis: seatAt),
      ...dumbbells,
    ],
    view: 26,
  );
}

ExerciseMotion preacherCurl() {
  const down = Pose.sym(
    torso: -80,
    arms: Limb(48, 52, s: 6),
    legs: _seatedLegs,
  );
  const up = Pose.sym(torso: -80, arms: Limb(48, -72, s: 6), legs: _seatedLegs);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(),
      BoxProp(
        const Vec3(0.24, 1.0, 0),
        const Vec3(0.14, 0.03, 0.18),
        pitch: -48,
      ),
      BeamProp(at(0.3, 0.9), at(0.3, 0)),
      ...toolProps(Tool.ezBar),
    ],
    view: 22,
  );
}

ExerciseMotion spiderCurl() {
  const legs = Limb(100, 92, s: 8);
  const down = Pose.sym(
    torso: -44,
    arms: Limb(90, 90, s: 6),
    legs: legs,
    neck: -16,
  );
  const up = Pose.sym(
    torso: -44,
    arms: Limb(88, -100, s: 6),
    legs: legs,
    neck: -16,
  );
  return ExerciseMotion(
    poses: const [down, up],
    anchorAt: standAt,
    props: [
      floor,
      padAlong(const Vec3(0.22, 0.96, 0), -44, 0.7),
      BeamProp(at(0.45, 0.96), at(0.45, 0)),
      ...toolProps(Tool.ezBar),
    ],
    view: 20,
  );
}

ExerciseMotion concentrationCurl() {
  const base = Pose(
    torso: -52,
    leftLeg: Limb(4, 96, s: 26),
    rightLeg: Limb(4, 96, s: 26),
    leftArm: Limb(80, 10, s: -10),
    rightArm: Limb(94, 94, s: 10),
    neck: -20,
  );
  final up = base.copyWith(rightArm: const Limb(94, -80, s: 10, s2: -10));
  return ExerciseMotion(
    poses: [base, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat(), const DumbbellProp(rHand)],
    view: -30,
    tilt: 8,
  );
}

ExerciseMotion wristCurl() {
  const base = Pose.sym(
    torso: -64,
    arms: Limb(64, 6, s: 6),
    legs: _seatedLegs,
    neck: -14,
  );
  final up = base.copyWith(arms: const Limb(64, -10, s: 6));
  return ExerciseMotion(
    poses: [base, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(),
      const BarbellProp(hands, halfLength: 0.4, plateRadius: 0.07),
    ],
    view: 24,
    periodMs: 1800,
  );
}
