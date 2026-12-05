import 'common.dart';

/// Legs: squats, presses, lunges, hinges for the hamstrings, hip work,
/// calves.
final Map<String, ExerciseMotion> legMotions = {
  'back_squats': squat(),
  'front_squats': squat(front: true),
  'smith_machine_squats': squat(smith: true),
  'hack_squats': hackSquat(),
  'pendulum_squats': hackSquat(pendulum: true),
  'leg_press': legPress(),
  'single_leg_press': legPress(single: true),
  'leg_press_calf_raises': legPress(calves: true),
  'leg_extensions': legExtension(),
  'bulgarian_split_squats': splitSquat(),
  'smith_machine_bulgarian_split_squats': splitSquat(smith: true),
  'goblet_squats': squat(goblet: true),
  'lunges': lunge(),
  'walking_lunges': walkingLunge(),
  'step_ups': stepUp(),
  'sissy_squats': sissySquat(),
  'sumo_squats': squat(sumo: true),
  'seated_leg_curls': seatedLegCurl(),
  'lying_leg_curls': lyingLegCurl(),
  'nordic_curls': nordic(),
  'glute_ham_raises': nordic(ghd: true),
  'hip_thrusts': hipThrust(),
  'smith_machine_hip_thrusts': hipThrust(smith: true),
  'single_leg_hip_thrusts': hipThrust(single: true),
  'glute_bridges': gluteBridge(),
  'cable_glute_kickbacks': cableKickback(),
  'hip_adductions': hipMachine(adduct: true),
  'hip_abductions': hipMachine(adduct: false),
  'cable_hip_abductions': cableHipAbduction(),
  'cable_hip_flexions': cableHipFlexion(),
  'standing_calf_raises': calfRaise(),
  'smith_machine_calf_raises': calfRaise(smith: true),
  'seated_calf_raises': seatedCalfRaise(),
};

// ─── Squats ───────────────────────────────────────────────────────────────────

ExerciseMotion squat({
  bool front = false,
  bool smith = false,
  bool goblet = false,
  bool sumo = false,
}) {
  final legsTop = sumo
      ? const Limb(90, 90, s: 24, s2: 2)
      : const Limb(90, 90, s: 6, s2: 4);
  final legsBottom = sumo
      ? const Limb(16, 104, s: 40, s2: 14)
      : const Limb(12, 116, s: 16, s2: 6);
  final upright = front || goblet || sumo;
  final top = Pose.sym(legs: legsTop, arms: const Limb(90, 90, s: 4));
  final bottom = Pose.sym(
    torso: upright ? -64 : -52,
    legs: legsBottom,
    arms: const Limb(90, 90, s: 4),
    neck: upright ? -12 : -20,
  );
  final PointOf? bar = front ? frontRack : (goblet || sumo ? null : onTraps);
  return ExerciseMotion(
    poses: [top, bottom],
    anchorAt: standAt,
    props: [
      floor,
      if (smith) ...smithRails(x: -0.02),
      if (bar != null) BarbellProp(bar),
      if (goblet) const DumbbellProp(hands, neutral: true, size: 1.3),
      if (sumo) const DumbbellProp(hands, neutral: true, size: 1.3),
    ],
    hands: switch ((front, goblet, sumo)) {
      (true, _, _) => handsOn(
        frontRack,
        half: 0.2,
        pole: const Vec3(1, 0.2, 0.3),
      ),
      (_, true, _) => handsOn(
        atChest,
        half: 0.05,
        pole: const Vec3(0, -1, 0.5),
      ),
      (_, _, true) => null,
      _ => handsOn(onTraps, half: 0.27, pole: const Vec3(-0.5, -1, 0.4)),
    },
    view: bar == onTraps ? -28 : 18,
  );
}

ExerciseMotion hackSquat({bool pendulum = false}) {
  final lean = pendulum ? -100.0 : -112.0;
  final top = Pose.sym(torso: lean, legs: const Limb(80, 84, s: 8));
  final bottom = Pose.sym(
    torso: lean - 4,
    legs: const Limb(-8, 112, s: 18, s2: 6),
  );
  Vec3 back(Skeleton s) => chestFront(s) * -0.07;
  return ExerciseMotion(
    poses: [top, bottom],
    anchorAt: const Vec3(0.3, 0.12, 0),
    props: [
      floor,
      padAlong(const Vec3(0.05, 0.08, 0), -18, 0.6),
      BeamProp((s) => s.pelvis + back(s), (s) => s.neck + back(s), width: 0.05),
      BeamProp(at(-0.9, 0.3), at(-0.1, 2.0)),
      LineProp((s) => s.lShoulder, (s) => s.lShoulder + chestFront(s) * 0.07),
      LineProp((s) => s.rShoulder, (s) => s.rShoulder + chestFront(s) * 0.07),
    ],
    hands: handsOn(
      (s) => s.pelvis + chestFront(s) * 0.02,
      half: 0.24,
      pole: const Vec3(0, -1, 1),
    ),
    view: 22,
  );
}

ExerciseMotion legPress({bool single = false, bool calves = false}) {
  const bent = Limb(-76, 22, s: 10);
  const straight = Limb(-34, -26, s: 8);
  final start = Pose.sym(
    torso: -140,
    legs: calves ? straight : bent,
    foot: -112,
    arms: const Limb(60, 40, s: 30),
  );
  var end = Pose.sym(
    torso: -140,
    legs: straight,
    foot: calves ? -70 : -112,
    arms: const Limb(60, 40, s: 30),
  );
  var poses = [start, end];
  if (single) {
    poses = [start, end.copyWith(leftLeg: bent)];
  }
  final press = dirOf(-30);
  final across = Vec3(-press.y, press.x, 0); // up the platform
  Vec3 plate(Skeleton s) => s.ankles + across * 0.04 + press * 0.04;
  return ExerciseMotion(
    poses: poses,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.4, 0),
    props: [
      floor,
      const BoxProp(Vec3(0.05, 0.33, 0), Vec3(0.2, 0.03, 0.15)),
      padAlong(const Vec3(-0.12, 0.36, 0), -140, 0.62),
      BeamProp(at(0, 0.3), at(0, 0)),
      LineProp(
        (s) => plate(s) + across * 0.26,
        (s) => plate(s) - across * 0.22,
      ),
      BeamProp(at(0.3, 0.05), at(1.6, 0.85)),
    ],
    view: 24,
  );
}

ExerciseMotion legExtension() {
  const down = Pose.sym(
    torso: -96,
    legs: Limb(0, 94, s: 6),
    arms: Limb(100, 40, s: 30),
  );
  const up = Pose.sym(
    torso: -96,
    legs: Limb(-2, -4, s: 6),
    arms: Limb(100, 40, s: 30),
  );
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -96),
      DiscProp(
        (s) => s.ankles + chestFront(s) * 0 + const Vec3(0.05, 0, 0),
        radius: 0.05,
      ),
    ],
    view: 24,
  );
}

ExerciseMotion splitSquat({bool smith = false}) {
  const top = Pose(
    torso: -88,
    rightLeg: Limb(84, 96, s: 6),
    leftLeg: Limb(110, 150, s: 6),
    leftFoot: 120,
  );
  const bottom = Pose(
    torso: -80,
    rightLeg: Limb(10, 106, s: 8),
    leftLeg: Limb(110, 150, s: 6),
    leftFoot: 120,
  );
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.rightFoot,
    anchorAt: const Vec3(0.35, ankleY, 0.12),
    props: [
      floor,
      ...flatBench(x0: -0.95, x1: -0.35, top: 0.44),
      if (smith) ...[
        ...smithRails(x: 0.0),
        const BarbellProp(onTraps),
      ] else
        ...dumbbells,
    ],
    hands: smith
        ? handsOn(onTraps, half: 0.27, pole: const Vec3(-0.5, -1, 0.4))
        : null,
    feet: Reach(
      (side) => side == Side.left ? at(-0.55, 0.5, -0.1) : null,
      pole: const Vec3(0.3, -1, 0),
    ),
    view: smith ? -24 : 22,
  );
}

ExerciseMotion lunge() {
  const top = Pose(rightLeg: Limb(80, 98, s: 6));
  const bottom = Pose(torso: -88, rightLeg: Limb(6, 102, s: 8));
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.rightFoot,
    anchorAt: const Vec3(0.45, ankleY, 0.12),
    props: [floor, ...hammerDumbbells],
    feet: Reach(
      (side) => side == Side.left ? at(-0.38, 0.1, -0.12) : null,
      pole: const Vec3(0.2, -1, 0),
    ),
    view: 22,
  );
}

ExerciseMotion walkingLunge() {
  const right = Pose(
    torso: -88,
    rightLeg: Limb(6, 102, s: 8),
    leftLeg: Limb(112, 172, s: 6),
    leftFoot: 100,
  );
  const mid = Pose(leftLeg: Limb(94, 90, s: 6), rightLeg: Limb(88, 92, s: 6));
  return ExerciseMotion(
    poses: [right, mid, right.mirrored, mid],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.82, 0),
    props: [const FloorProp(0.0), ...hammerDumbbells],
    view: 22,
    periodMs: 3600,
  );
}

ExerciseMotion stepUp() {
  const bottom = Pose(
    torso: -80,
    rightLeg: Limb(-2, 112, s: 6),
    leftLeg: Limb(98, 92, s: 6),
  );
  const top = Pose(
    rightLeg: Limb(90, 90, s: 6),
    leftLeg: Limb(78, 130, s: 6),
    leftFoot: 40,
  );
  return ExerciseMotion(
    poses: const [bottom, top],
    anchor: MotionAnchor.rightFoot,
    anchorAt: const Vec3(0.42, 0.5, 0.12),
    props: [
      floor,
      const BoxProp(Vec3(0.45, 0.22, 0), Vec3(0.26, 0.22, 0.3)),
      ...hammerDumbbells,
    ],
    view: 24,
  );
}

ExerciseMotion sissySquat() {
  const top = Pose.sym(arms: Limb(20, 10, s: 10));
  const bottom = Pose.sym(
    torso: -140,
    legs: Limb(36, 146, s: 10),
    foot: 32,
    arms: Limb(10, 0, s: 10),
    neck: 20,
  );
  return const ExerciseMotion(
    poses: [top, bottom],
    anchor: MotionAnchor.toes,
    anchorAt: Vec3(0.13, 0.01, 0),
    props: [floor],
    view: 22,
  );
}

// ─── Hamstrings ───────────────────────────────────────────────────────────────

ExerciseMotion seatedLegCurl() {
  const out = Pose.sym(
    torso: -100,
    legs: Limb(-4, 0, s: 6),
    arms: Limb(100, 40, s: 30),
  );
  const curled = Pose.sym(
    torso: -100,
    legs: Limb(-4, 100, s: 6),
    arms: Limb(100, 40, s: 30),
  );
  return ExerciseMotion(
    poses: const [out, curled],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -100),
      const BoxProp(Vec3(0.3, 0.6, 0), Vec3(0.08, 0.03, 0.15)),
      DiscProp((s) => s.ankles + const Vec3(-0.02, -0.05, 0), radius: 0.05),
    ],
    view: 24,
  );
}

ExerciseMotion lyingLegCurl() {
  const out = Pose.sym(
    torso: 0,
    legs: Limb(180, 180, s: 4),
    foot: 90,
    arms: Limb(88, 4, s: 12),
    neck: -10,
  );
  const curled = Pose.sym(
    torso: 0,
    legs: Limb(180, -70, s: 4),
    foot: 20,
    arms: Limb(88, 4, s: 12),
    neck: -10,
  );
  return ExerciseMotion(
    poses: const [out, curled],
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.55, 0),
    props: [
      const FloorProp(-0.02),
      ...flatBench(x0: -0.65, x1: 0.75, top: 0.48),
      DiscProp((s) => s.ankles + const Vec3(0, 0.06, 0), radius: 0.05),
    ],
    view: 22,
    tilt: 8,
  );
}

ExerciseMotion nordic({bool ghd = false}) {
  final y = ghd ? 0.85 : 0.06;
  const up = Pose.sym(
    legs: Limb(90, 180, s: 6),
    foot: 90,
    arms: Limb(80, 40, s: 20),
  );
  const down = Pose.sym(
    torso: -24,
    legs: Limb(156, 180, s: 6),
    foot: 90,
    arms: Limb(60, 40, s: 22),
    neck: -10,
  );
  return ExerciseMotion(
    poses: const [up, down],
    anchor: MotionAnchor.knees,
    anchorAt: Vec3(0, y, 0),
    props: [
      FloorProp(ghd ? 0 : 0),
      if (ghd) ...[
        const BoxProp(Vec3(-0.06, 0.8, 0), Vec3(0.14, 0.04, 0.15)),
        BeamProp(at(-0.1, 0.76), at(-0.1, 0)),
        BeamProp(at(-0.5, 0.95), at(-0.5, 0)),
      ] else
        const BoxProp(Vec3(-0.15, 0.02, 0), Vec3(0.3, 0.02, 0.16)),
      DiscProp((s) => s.ankles + const Vec3(0, 0.06, 0), radius: 0.04),
    ],
    view: 22,
    periodMs: 3200,
  );
}

// ─── Glutes and hips ──────────────────────────────────────────────────────────

ExerciseMotion hipThrust({bool smith = false, bool single = false}) {
  const down = Pose.sym(torso: 212);
  const up = Pose.sym(torso: 180);
  var poses = [down, up];
  if (single) {
    poses = [
      down.copyWith(
        leftLeg: const Limb(4, 4, s: 6),
        arms: const Limb(180, 180, s: 60),
      ),
      up.copyWith(
        leftLeg: const Limb(-6, -6, s: 6),
        arms: const Limb(180, 180, s: 60),
      ),
    ];
  }
  return ExerciseMotion(
    poses: poses,
    anchor: MotionAnchor.shoulders,
    anchorAt: const Vec3(0, 0.47, 0),
    props: [
      floor,
      ...flatBench(x0: -0.62, x1: 0.06, top: 0.42),
      if (smith) ...smithRails(x: 0.5, height: 1.0),
      if (!single) const BarbellProp(atHips),
    ],
    hands: single
        ? null
        : handsOn(atHips, half: 0.3, pole: const Vec3(0, 1, 0.5)),
    feet: Reach(
      (side) => single && side == Side.left
          ? null
          : at(0.86, ankleY, 0.15 * side.sign),
      pole: const Vec3(1, 1, 0.2),
    ),
    view: 24,
    tilt: 8,
  );
}

ExerciseMotion gluteBridge() {
  const down = Pose.sym(torso: 178, arms: Limb(2, 2, s: 14));
  const up = Pose.sym(torso: 160, arms: Limb(16, 0, s: 14));
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.shoulders,
    anchorAt: const Vec3(0, 0.09, 0),
    props: const [floor],
    feet: feetAt(0.82, half: 0.14, pole: const Vec3(1, 1, 0.2)),
    view: 24,
    tilt: 8,
  );
}

ExerciseMotion cableKickback() {
  const base = Pose(
    torso: -66,
    leftLeg: Limb(88, 94, s: 6),
    rightLeg: Limb(96, 94, s: 6),
    leftArm: Limb(10, 10, s: 10),
    rightArm: Limb(10, 10, s: 10),
  );
  final back = base.copyWith(rightLeg: const Limb(150, 160, s: 6));
  return ExerciseMotion(
    poses: [base, back],
    anchor: MotionAnchor.leftFoot,
    anchorAt: const Vec3(0, ankleY, -0.12),
    props: [
      floor,
      CableProp(at(0.62, 0.12), rAnkle),
      BeamProp(at(0.62, 0), at(0.62, 1.9)),
    ],
    view: 20,
  );
}

ExerciseMotion hipMachine({required bool adduct}) {
  const open = Pose.sym(
    torso: -96,
    legs: Limb(0, 90, s: 38, s2: 2),
    arms: Limb(100, 40, s: 30),
  );
  const shut = Pose.sym(
    torso: -96,
    legs: Limb(0, 90, s: 6, s2: 0),
    arms: Limb(100, 40, s: 30),
  );
  return ExerciseMotion(
    poses: adduct ? const [open, shut] : const [shut, open],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat(backAngle: -96)],
    view: -62,
    tilt: 14,
  );
}

ExerciseMotion cableHipAbduction() {
  const base = Pose(leftArm: Limb(60, 30, s: -30, s2: -20));
  final out = base.copyWith(rightLeg: const Limb(90, 90, s: 38), lean: -6);
  return ExerciseMotion(
    poses: [base, out],
    anchor: MotionAnchor.leftFoot,
    anchorAt: const Vec3(0, ankleY, -0.08),
    props: [
      floor,
      CableProp(at(0.0, 0.1, -0.55), rAnkle),
      BeamProp(at(0.0, 0, -0.55), at(0.0, 1.9, -0.55)),
    ],
    view: -70,
    tilt: 6,
  );
}

ExerciseMotion cableHipFlexion() {
  const base = Pose(
    rightLeg: Limb(96, 94, s: 6),
    leftArm: Limb(80, 40, s: -10),
  );
  final up = base.copyWith(rightLeg: const Limb(4, 88, s: 6));
  return ExerciseMotion(
    poses: [base, up],
    anchor: MotionAnchor.leftFoot,
    anchorAt: const Vec3(0, ankleY, -0.12),
    props: [floor, CableProp(at(-0.65, 0.1), rAnkle)],
    view: 20,
  );
}

// ─── Calves ───────────────────────────────────────────────────────────────────

ExerciseMotion calfRaise({bool smith = false}) {
  const down = Pose.sym(foot: -18, arms: Limb(90, 90, s: 8));
  const up = Pose.sym(foot: 40, arms: Limb(90, 90, s: 8));
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.toes,
    anchorAt: const Vec3(0.1, 0.12, 0),
    props: [
      floor,
      const BoxProp(Vec3(0.12, 0.05, 0), Vec3(0.12, 0.05, 0.25)),
      if (smith) ...[
        ...smithRails(x: -0.02),
        const BarbellProp(onTraps),
      ] else
        ...hammerDumbbells,
    ],
    hands: smith
        ? handsOn(onTraps, half: 0.27, pole: const Vec3(-0.5, -1, 0.4))
        : null,
    view: smith ? -24 : 22,
    periodMs: 1800,
  );
}

ExerciseMotion seatedCalfRaise() {
  const down = Pose.sym(
    torso: -88,
    legs: Limb(0, 92, s: 8),
    foot: -14,
    arms: Limb(70, 20, s: 10),
  );
  const up = Pose.sym(
    torso: -88,
    legs: Limb(0, 92, s: 8),
    foot: 34,
    arms: Limb(70, 20, s: 10),
  );
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.toes,
    anchorAt: const Vec3(0.55, 0.12, 0),
    props: [
      floor,
      const BoxProp(Vec3(0.55, 0.05, 0), Vec3(0.12, 0.05, 0.25)),
      BeamProp(
        (s) => s.pelvis - const Vec3(0, 0.06, 0),
        (s) => Vec3(s.pelvis.x, 0, 0),
      ),
      LineProp(
        (s) => s.knees + const Vec3(-0.12, 0.05, 0),
        (s) => s.knees + const Vec3(0.08, 0.05, 0),
      ),
    ],
    view: 22,
    periodMs: 1800,
  );
}
