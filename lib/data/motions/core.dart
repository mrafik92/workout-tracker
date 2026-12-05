import 'back.dart' show pullUp;
import 'chest.dart' show pushUp;
import 'common.dart';

/// Core and neck: crunches, raises, planks, rotations, carries.
final Map<String, ExerciseMotion> coreMotions = {
  'crunches': crunch(),
  'sit_ups': sitUp(),
  'decline_sit_ups': declineSitUp(),
  'weighted_decline_sit_ups': declineSitUp(weighted: true),
  'v_ups': vUp(),
  'cable_crunches': cableCrunch(),
  'machine_crunches': machineCrunch(),
  'reverse_crunches': reverseCrunch(),
  'decline_reverse_crunches': reverseCrunch(decline: true),
  'lying_leg_raises': lyingLegRaise(),
  'hanging_knee_raises': hangingRaise(knees: true),
  'hanging_leg_raises': hangingRaise(),
  'toes_to_bar': hangingRaise(toBar: true),
  'hanging_windshield_wipers': windshieldWipers(),
  'dragon_flags': dragonFlag(),
  'plank': plank(),
  'hollow_body_hold': hollowHold(),
  'kneeling_ab_wheel_rollouts': abWheel(),
  'standing_ab_wheel_rollouts': abWheel(standing: true),
  'dead_bugs': deadBug(),
  'mountain_climbers': mountainClimbers(),
  'side_plank': sidePlank(),
  'copenhagen_plank': sidePlank(copenhagen: true),
  'l_sit_hold': lSit(),
  'bicycle_crunches': bicycleCrunch(),
  'russian_twists': russianTwist(),
  'weighted_russian_twists': russianTwist(weighted: true),
  'cable_woodchoppers': woodchopper(),
  'pallof_press': pallofPress(),
  'suitcase_carry': suitcaseCarry(),
  'farmers_walk': suitcaseCarry(both: true),
  'captains_chair_leg_raises': captainsChair(),
  'neck_curls': neckWork(curl: true),
  'neck_extensions': neckWork(curl: false),
};

/// Hands laced behind the head.
Reach get _handsBehindHead => Reach(
  (side) =>
      (s) => s.head - chestFront(s) * 0.06 + Vec3(0, 0, 0.08 * side.sign),
  pole: const Vec3(0, 0, 1),
);

/// Knees up, feet flat, for floor work on the back.
const _hooked = Limb(-52, 60, s: 8, s2: 2);

ExerciseMotion crunch() {
  const down = Pose.sym(torso: 180, legs: _hooked);
  const up = Pose.sym(torso: 208, legs: _hooked, neck: 14);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: const [floor],
    hands: _handsBehindHead,
    view: 26,
    tilt: 14,
    periodMs: 2000,
  );
}

ExerciseMotion sitUp() {
  const down = Pose.sym(torso: 180, legs: _hooked);
  const up = Pose.sym(torso: 266, legs: _hooked, neck: 10);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: const [floor],
    hands: handsOn(atChest, half: 0.05, pole: const Vec3(0, -1, 1)),
    view: 24,
    tilt: 10,
  );
}

ExerciseMotion declineSitUp({bool weighted = false}) {
  const legs = Limb(-24, 70, s: 8, s2: 4);
  const down = Pose.sym(torso: 160, legs: legs);
  const up = Pose.sym(torso: 262, legs: legs, neck: 10);
  return ExerciseMotion(
    poses: const [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.62, 0),
    props: [
      floor,
      padAlong(const Vec3(0.3, 0.68, 0), 160, 1.15),
      BeamProp(at(-0.2, 0.5), at(-0.2, 0)),
      BeamProp(at(0.5, 0.6), at(0.5, 0)),
      DiscProp((s) => s.ankles + const Vec3(-0.03, -0.07, 0), radius: 0.04),
      if (weighted) const DiscProp(atChest, radius: 0.1, facingForward: true),
    ],
    hands: handsOn(atChest, half: 0.05, pole: const Vec3(0, -1, 1)),
    view: 24,
    tilt: 8,
  );
}

ExerciseMotion vUp() {
  const flat = Pose.sym(
    torso: 180,
    legs: Limb(0, 0, s: 4),
    arms: Limb(180, 180, s: 8),
  );
  // 312 is -48 reached over the head, not through the floor.
  const folded = Pose.sym(
    torso: 228,
    legs: Limb(-50, -50, s: 4),
    arms: Limb(312, 312, s: 8),
  );
  return const ExerciseMotion(
    poses: [flat, folded],
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: [floor],
    view: 24,
    tilt: 10,
  );
}

ExerciseMotion cableCrunch() {
  // The hips stay high over the knees; the trunk curls down until the
  // elbows reach the thighs, head well clear of the floor.
  const up = Pose.sym(torso: -70, legs: Limb(96, 180, s: 8), foot: 90);
  const down = Pose.sym(
    torso: 6,
    legs: Limb(104, 180, s: 8),
    foot: 90,
    neck: 26,
  );
  return ExerciseMotion(
    poses: const [up, down],
    anchor: MotionAnchor.knees,
    anchorAt: const Vec3(0, 0.06, 0),
    props: [
      floor,
      ...cable(at(0.45, 2.0), grip: Grip.rope),
    ],
    hands: Reach(
      (side) =>
          (s) =>
              s.head +
              chestFront(s) * 0.07 -
              torsoUp(s) * 0.05 +
              Vec3(0, 0, 0.07 * side.sign),
      pole: const Vec3(0, -1, 0.6),
    ),
    view: 22,
  );
}

ExerciseMotion machineCrunch() {
  const up = Pose.sym(torso: -94, legs: Limb(0, 95, s: 10));
  const down = Pose.sym(torso: -42, legs: Limb(0, 95, s: 10), neck: 18);
  return ExerciseMotion(
    poses: const [up, down],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat()],
    hands: Reach(
      (side) =>
          (s) => s.shoulder(side) + torsoUp(s) * 0.12 + chestFront(s) * 0.06,
      pole: const Vec3(1, -1, 0.5),
    ),
    view: 22,
  );
}

ExerciseMotion reverseCrunch({bool decline = false}) {
  final base = decline ? 164.0 : 180.0;
  final tucked = Pose.sym(
    torso: base,
    legs: const Limb(-84, 4, s: 4),
    arms: const Limb(178, -120, s: 12),
  );
  final curled = Pose.sym(
    torso: base - 14,
    legs: const Limb(-136, -30, s: 4),
    arms: const Limb(178, -120, s: 12),
  );
  return ExerciseMotion(
    poses: [tucked, curled],
    anchor: MotionAnchor.shoulders,
    anchorAt: decline ? const Vec3(0, 0.82, 0) : const Vec3(0, 0.08, 0),
    props: [
      floor,
      if (decline) ...[
        padAlong(const Vec3(0.55, 0.7, 0), 164, 1.15),
        BeamProp(at(-0.35, 0.78), at(-0.35, 0)),
        BeamProp(at(0.4, 0.56), at(0.4, 0)),
      ],
    ],
    view: 24,
    tilt: 10,
  );
}

ExerciseMotion captainsChair() {
  const arms = Limb(90, 0, s: 14);
  const hang = Pose.sym(torso: -90, arms: arms, legs: Limb(94, 94, s: 4));
  const up = Pose.sym(torso: -94, arms: arms, legs: Limb(-6, 88, s: 6));
  return ExerciseMotion(
    poses: const [hang, up],
    anchor: MotionAnchor.shoulders,
    anchorAt: const Vec3(0, 1.75, 0),
    props: [
      floor,
      padAlong(const Vec3(-0.08, 0.95, 0), -90, 0.7, halfWidth: 0.12),
      for (final z in [-0.2, 0.2]) ...[
        BeamProp(at(-0.05, 1.42, z), at(0.3, 1.42, z), width: 0.04),
        BeamProp(at(-0.1, 1.42, z), at(-0.1, 0, z)),
      ],
    ],
    view: 26,
  );
}

ExerciseMotion lyingLegRaise() {
  const down = Pose.sym(
    torso: 180,
    legs: Limb(-4, -4, s: 4),
    arms: Limb(4, 2, s: 14),
  );
  const up = Pose.sym(
    torso: 180,
    legs: Limb(-88, -88, s: 4),
    arms: Limb(4, 2, s: 14),
  );
  return const ExerciseMotion(
    poses: [down, up],
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: [floor],
    view: 26,
    tilt: 10,
  );
}

ExerciseMotion hangingRaise({bool knees = false, bool toBar = false}) {
  const hangArms = Limb(-90, -90, s: 16, s2: 4);
  const hang = Pose.sym(torso: -88, arms: hangArms, legs: Limb(94, 96, s: 3));
  final up = switch ((knees, toBar)) {
    (true, _) => const Pose.sym(
      torso: -96,
      arms: hangArms,
      legs: Limb(-10, 86, s: 6),
    ),
    (_, true) => const Pose.sym(
      torso: -118,
      arms: hangArms,
      legs: Limb(-84, -84, s: 4),
    ),
    _ => const Pose.sym(torso: -100, arms: hangArms, legs: Limb(-2, -2, s: 4)),
  };
  return pullUp().copyWith(poses: [hang, up], view: 28, periodMs: 2600);
}

ExerciseMotion windshieldWipers() {
  const arms = Limb(-90, -90, s: 16, s2: 4);
  const center = Pose(
    torso: -100,
    leftArm: arms,
    rightArm: arms,
    leftLeg: Limb(-80, -80, s: 3),
    rightLeg: Limb(-80, -80, s: 3),
  );
  final right = center.copyWith(
    leftLeg: const Limb(-80, -80, s: -42),
    rightLeg: const Limb(-80, -80, s: 46),
    lean: 8,
  );
  return pullUp().copyWith(
    poses: [center, right, center, right.mirrored],
    loop: MotionLoop.cycle,
    view: -50,
    periodMs: 4000,
  );
}

ExerciseMotion dragonFlag() {
  const up = Pose.sym(
    torso: 100,
    legs: Limb(-80, -80, s: 3),
    arms: Limb(180, -90, s: 14),
  );
  const down = Pose.sym(
    torso: 168,
    legs: Limb(-12, -12, s: 3),
    arms: Limb(180, -90, s: 14),
  );
  return ExerciseMotion(
    poses: const [up, down],
    anchor: MotionAnchor.shoulders,
    anchorAt: const Vec3(0, 0.47, 0),
    props: [const FloorProp(-0.02), ...flatBench(x0: -0.4, x1: 0.6, top: 0.42)],
    hands: Reach(
      (side) => at(-0.3, 0.47, 0.12 * side.sign),
      pole: const Vec3(0, 1, 0.5),
    ),
    view: 22,
    tilt: 8,
    periodMs: 3200,
  );
}

ExerciseMotion plank() {
  const hold = Pose.sym(
    torso: -8,
    arms: Limb(90, 0, s: 4),
    legs: Limb(172, 172, s: 3),
    foot: 95,
    neck: 10,
  );
  return ExerciseMotion(
    poses: [
      hold,
      hold.copyWith(torso: -6, legs: const Limb(171, 173, s: 3)),
    ],
    loop: MotionLoop.hold,
    anchorAt: const Vec3(0, Body.foot, 0),
    props: const [floor],
    view: 16,
    tilt: 10,
    periodMs: 3600,
  );
}

ExerciseMotion hollowHold() {
  const hold = Pose.sym(
    torso: 194,
    legs: Limb(-12, -12, s: 3),
    arms: Limb(170, 170, s: 8),
    neck: 18,
  );
  return ExerciseMotion(
    poses: [
      hold,
      hold.copyWith(torso: 192, legs: const Limb(-10, -10, s: 3)),
    ],
    loop: MotionLoop.hold,
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: const [floor],
    view: 24,
    tilt: 10,
    periodMs: 3600,
  );
}

ExerciseMotion abWheel({bool standing = false}) {
  final start = standing
      ? const Pose.sym(
          torso: 70,
          legs: Limb(90, 90, s: 4),
          arms: Limb(80, 80, s: 6),
          neck: -20,
        )
      : const Pose.sym(
          torso: -30,
          legs: Limb(100, 180, s: 6),
          foot: 90,
          arms: Limb(90, 90, s: 6),
          neck: -10,
        );
  final out = standing
      ? const Pose.sym(
          torso: -8,
          legs: Limb(170, 170, s: 4),
          arms: Limb(-6, -6, s: 6),
          foot: 90,
        )
      : const Pose.sym(
          torso: -8,
          legs: Limb(158, 180, s: 6),
          foot: 90,
          arms: Limb(-6, -6, s: 6),
        );
  const wheelR = 0.09;
  return ExerciseMotion(
    poses: [start, out],
    anchor: standing ? MotionAnchor.toes : MotionAnchor.knees,
    anchorAt: standing ? const Vec3(0, 0.01, 0) : const Vec3(0, 0.06, 0),
    props: const [
      floor,
      WheelProp(hands, radius: wheelR),
    ],
    hands: Reach(
      (side) =>
          (s) => Vec3(s.hands.x, wheelR, 0.08 * side.sign),
      pole: const Vec3(0, 1, 0.3),
    ),
    view: 22,
    periodMs: 3000,
  );
}

ExerciseMotion deadBug() {
  const rest = Pose.sym(
    torso: 180,
    arms: Limb(-90, -90, s: 6),
    legs: Limb(-90, 0, s: 6),
  );
  final reach = rest.copyWith(
    // -184 is 176 reached over the top, not through the floor.
    rightArm: const Limb(-184, -184, s: 6),
    leftLeg: const Limb(-8, -8, s: 6),
  );
  return ExerciseMotion(
    poses: [rest, reach, rest, reach.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: const [floor],
    view: 34,
    tilt: 16,
    periodMs: 4400,
  );
}

ExerciseMotion mountainClimbers() {
  // Hips a little high, so the knee clears the floor as it swings under.
  final top = pushUp().poses.first.copyWith(
    torso: -15,
    legs: const Limb(156, 156, s: 3),
    foot: 120,
  );
  // The tucked shin points back and up, so the foot never drags through
  // the floor on the way in or out.
  final right = top.copyWith(
    rightLeg: const Limb(30, 196, s: 4),
    rightFoot: 196,
  );
  final left = top.copyWith(leftLeg: const Limb(30, 196, s: 4), leftFoot: 196);
  return pushUp().copyWith(
    poses: [right, top, left, top],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.hands,
    anchorAt: const Vec3(0.9, 0.05, 0),
    hands: Reach((_) => null),
    periodMs: 900,
  );
}

ExerciseMotion sidePlank({bool copenhagen = false}) {
  // Posed standing, then rolled onto the right side.
  final hold = Pose(
    lean: -22,
    roll: 90,
    rightArm: const Limb(90, 0, s: 82),
    leftArm: const Limb(90, 90, s: -8),
    rightLeg: const Limb(90, 90, s: 20),
    leftLeg: copenhagen
        ? const Limb(90, 90, s: -26)
        : const Limb(90, 90, s: -20),
  );
  return ExerciseMotion(
    poses: [hold, hold.copyWith(lean: -20)],
    loop: MotionLoop.hold,
    anchor: copenhagen ? MotionAnchor.leftFoot : MotionAnchor.rightFoot,
    anchorAt: copenhagen ? const Vec3(0, 0.46, 0.85) : const Vec3(0, 0.05, 0.8),
    props: [
      floor,
      if (copenhagen) ...[
        const BoxProp(Vec3(0, 0.39, 0.95), Vec3(0.14, 0.035, 0.3)),
        BeamProp(at(0, 0.36, 0.85), at(0, 0, 0.85)),
      ],
    ],
    view: -84,
    tilt: 8,
    periodMs: 3600,
  );
}

ExerciseMotion lSit() {
  const hold = Pose.sym(
    torso: -92,
    legs: Limb(-2, -2, s: 3),
    arms: Limb(92, 92, s: 12),
  );
  return ExerciseMotion(
    poses: [
      hold,
      hold.copyWith(legs: const Limb(2, 2, s: 3)),
    ],
    loop: MotionLoop.hold,
    anchor: MotionAnchor.hands,
    anchorAt: const Vec3(0, 0.12, 0),
    props: [
      floor,
      for (final z in [-0.2, 0.2]) ...[
        BeamProp(at(-0.15, 0.12, z), at(0.15, 0.12, z)),
        BeamProp(at(-0.12, 0.12, z), at(-0.12, 0, z)),
        BeamProp(at(0.12, 0.12, z), at(0.12, 0, z)),
      ],
    ],
    view: 24,
    periodMs: 3600,
  );
}

ExerciseMotion bicycleCrunch() {
  const right = Pose(
    torso: 196,
    twist: -24,
    neck: 14,
    rightLeg: Limb(-60, 30, s: 6),
    leftLeg: Limb(-6, -6, s: 4),
  );
  return ExerciseMotion(
    poses: [right, right.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: const [floor],
    hands: _handsBehindHead,
    view: 30,
    tilt: 14,
    periodMs: 1600,
  );
}

ExerciseMotion russianTwist({bool weighted = false}) {
  const legs = Limb(-34, 38, s: 8, s2: 4);
  const right = Pose(
    torso: -132,
    twist: -30,
    leftLeg: legs,
    rightLeg: legs,
    leftArm: Limb(50, 20, s: -40),
    rightArm: Limb(50, 20, s: 30),
  );
  return ExerciseMotion(
    poses: [right, right.mirrored],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: floorAt,
    props: [
      floor,
      if (weighted) const DiscProp(hands, radius: 0.09, facingForward: true),
    ],
    hands: Reach(
      (side) =>
          (s) => s.hands + Vec3(0, 0, 0.03 * side.sign),
      pole: const Vec3(0, -1, 0.5),
    ),
    view: -40,
    tilt: 18,
    periodMs: 1800,
  );
}

ExerciseMotion woodchopper() {
  const legs = Pose(
    leftLeg: Limb(90, 90, s: 16),
    rightLeg: Limb(90, 90, s: 16),
  );
  final high = legs.copyWith(
    twist: 30,
    arms: const Limb(-40, -40, s: 50),
    leftArm: const Limb(-30, -30, s: -20),
    rightArm: const Limb(-40, -40, s: 55),
  );
  final low = legs.copyWith(
    twist: -34,
    torso: -76,
    leftArm: const Limb(70, 70, s: -55),
    rightArm: const Limb(70, 70, s: 15),
    leftLeg: const Limb(70, 110, s: 18),
    rightLeg: const Limb(70, 110, s: 18),
  );
  return ExerciseMotion(
    poses: [high, low],
    anchorAt: standAt,
    props: [floor, CableProp(at(0.05, 2.0, 0.9), hands, handleWidth: 0.04)],
    view: -70,
    tilt: 6,
  );
}

ExerciseMotion pallofPress() {
  const legs = Limb(90, 90, s: 14);
  const chest = Pose.sym(arms: Limb(100, -40, s: 10, s2: -30), legs: legs);
  const out = Pose.sym(arms: Limb(0, 0, s: 2, s2: -2), legs: legs);
  return ExerciseMotion(
    poses: const [chest, out],
    anchorAt: standAt,
    props: [floor, CableProp(at(0.1, 1.15, 1.0), hands, handleWidth: 0.04)],
    view: -40,
    tilt: 6,
  );
}

ExerciseMotion suitcaseCarry({bool both = false}) {
  final a = Pose(
    lean: both ? 0 : -5,
    rightArm: const Limb(90, 90, s: 8),
    leftArm: both ? const Limb(90, 90, s: 8) : const Limb(70, 50, s: 6),
    leftLeg: Limb(66, 100, s: 4),
    rightLeg: Limb(112, 104, s: 4),
    rightFoot: 20,
  );
  final b = a.copyWith(
    leftArm: both ? null : const Limb(110, 90, s: 6),
    leftLeg: const Limb(112, 104, s: 4),
    rightLeg: const Limb(66, 100, s: 4),
    leftFoot: 20,
    rightFoot: 0,
  );
  return ExerciseMotion(
    poses: [a, b],
    loop: MotionLoop.cycle,
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.9, 0),
    props: [
      floor,
      const DumbbellProp(rHand, neutral: true),
      if (both) const DumbbellProp(lHand, neutral: true),
    ],
    view: 22,
    periodMs: 1400,
  );
}

ExerciseMotion neckWork({required bool curl}) {
  final lying = curl
      ? const Pose.sym(
          torso: 180,
          legs: Limb(8, 96, s: 14, s2: 10),
          arms: Limb(30, 0, s: 20),
        )
      : const Pose.sym(
          torso: 0,
          legs: Limb(180, 180, s: 6),
          foot: 90,
          arms: Limb(88, 4, s: 18),
        );
  return ExerciseMotion(
    poses: [
      lying.copyWith(neck: curl ? -40 : 50),
      lying.copyWith(neck: curl ? 40 : -30),
    ],
    anchor: MotionAnchor.pelvis,
    anchorAt: curl ? benchAt : const Vec3(0, 0.55, 0),
    props: [
      const FloorProp(-0.02),
      if (curl)
        ...flatBench(x0: -0.55, x1: 0.22)
      else
        ...flatBench(x0: -0.4, x1: 0.48, top: 0.48),
    ],
    view: 22,
    tilt: 10,
  );
}
