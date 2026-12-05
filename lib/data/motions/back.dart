import 'chest.dart' show Tool, toolProps;
import 'common.dart';

/// Back: pull-ups, pulldowns, rows, shrugs, hinges.
final Map<String, ExerciseMotion> backMotions = {
  'pull_ups': pullUp(),
  'wide_grip_pull_ups': pullUp(wide: true),
  'neutral_grip_pull_ups': pullUp(narrow: true),
  'weighted_pull_ups': pullUp(weighted: true),
  'weighted_neutral_grip_pull_ups': pullUp(narrow: true, weighted: true),
  'chin_ups': pullUp(chin: true),
  'weighted_chin_ups': pullUp(chin: true, weighted: true),
  'lat_pulldowns': latPulldown(),
  'wide_grip_lat_pulldowns': latPulldown(width: 1.4),
  'neutral_grip_lat_pulldowns': latPulldown(width: 0.5, grip: Grip.vBar),
  'close_grip_lat_pulldowns': latPulldown(width: 0.5, grip: Grip.vBar),
  'underhand_lat_pulldowns': latPulldown(width: 0.6, underhand: true),
  'v_bar_lat_pulldowns': latPulldown(width: 0.3, grip: Grip.vBar),
  'single_arm_lat_pulldowns': latPulldown(width: 0.7, single: true),
  'single_arm_db_rows': singleArmDbRow(),
  'single_arm_cable_rows': singleArmCableRow(),
  'meadows_rows': landmineRow(single: true),
  'underhand_bb_rows': hingeRow(underhand: true),
  'straight_arm_pulldowns': straightArmPulldown(),
  'rope_straight_arm_pulldowns': straightArmPulldown(grip: Grip.rope),
  'db_pullovers': dbPullover(),
  'bb_rows': hingeRow(),
  'wide_grip_bb_rows': hingeRow(width: 1.6),
  'pendlay_rows': hingeRow(pendlay: true),
  'smith_machine_rows': hingeRow(tool: Tool.smith),
  'seated_cable_rows': seatedCableRow(),
  'wide_grip_seated_cable_rows': seatedCableRow(grip: Grip.bar, wide: true),
  'close_grip_seated_cable_rows': seatedCableRow(),
  'v_bar_seated_cable_rows': seatedCableRow(),
  'straight_bar_seated_cable_rows': seatedCableRow(grip: Grip.bar),
  't_bar_rows': landmineRow(),
  'chest_supported_rows': chestSupportedRow(),
  'machine_rows': machineRow(),
  'inverted_rows': invertedRow(),
  'db_shrugs': shrug(Tool.dumbbell),
  'bb_shrugs': shrug(Tool.barbell),
  'smith_machine_shrugs': shrug(Tool.smith),
  'cable_shrugs': shrug(null),
  'deadlifts': deadlift(),
  'sumo_deadlifts': deadlift(sumo: true),
  'back_extensions': backExtension(),
  'weighted_back_extensions': backExtension(weighted: true),
  'good_mornings': goodMorning(),
  'romanian_deadlifts': romanianDeadlift(),
  'db_romanian_deadlifts': romanianDeadlift(tool: Tool.hammer),
  'smith_machine_romanian_deadlifts': romanianDeadlift(tool: Tool.smith),
  'stiff_leg_deadlifts': romanianDeadlift(stiff: true),
};

// ─── Vertical pulls ───────────────────────────────────────────────────────────

ExerciseMotion pullUp({
  bool wide = false,
  bool narrow = false,
  bool chin = false,
  bool weighted = false,
}) {
  final hangS = wide ? 30.0 : (narrow || chin ? 4.0 : 18.0);
  const legs = Limb(98, 128, s: 3);
  final hang = Pose.sym(
    torso: -88,
    arms: Limb(-90, -90, s: hangS, s2: hangS * 0.3),
    legs: legs,
  );
  final top = chin || narrow
      ? const Pose.sym(
          torso: -98,
          arms: Limb(62, -104, s: 18, s2: -8),
          legs: legs,
          neck: -10,
        )
      : Pose.sym(
          torso: -96,
          arms: Limb(90, -90, s: wide ? 70 : 58, s2: wide ? 0 : -8),
          legs: legs,
          neck: -10,
        );
  return ExerciseMotion(
    poses: [hang, top],
    anchor: MotionAnchor.hands,
    anchorAt: const Vec3(0, 2.15, 0),
    props: [
      pullUpBar(2.16, half: 0.6),
      if (weighted) ...[
        LineProp((s) => s.pelvis, (s) => s.pelvis + const Vec3(0.05, -0.26, 0)),
        DiscProp(
          (s) => s.pelvis + const Vec3(0.05, -0.32, 0),
          radius: 0.09,
          facingForward: true,
        ),
      ],
    ],
    view: 50,
    tilt: 4,
  );
}

ExerciseMotion latPulldown({
  double width = 1,
  Grip grip = Grip.bar,
  bool underhand = false,
  bool single = false,
}) {
  const legs = Limb(0, 95, s: 8);
  final top = Pose.sym(
    torso: -98,
    arms: Limb(-92, -90, s: 28 * width, s2: 18 * width),
    legs: legs,
  );
  final bottom = Pose.sym(
    torso: -106,
    arms: underhand || width < 0.7
        ? const Limb(108, -76, s: 14, s2: -4)
        : Limb(100, -70, s: 35 * width.clamp(0.8, 1.3), s2: -5),
    legs: legs,
    neck: -12,
  );
  var poses = [top, bottom];
  if (single) {
    const rest = Limb(70, 10, s: 10);
    poses = [
      top.copyWith(leftArm: rest),
      bottom.copyWith(leftArm: rest, torso: -98, lean: -8),
    ];
  }
  return ExerciseMotion(
    poses: poses,
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(),
      const BoxProp(Vec3(0.42, 0.6, 0), Vec3(0.05, 0.04, 0.16)),
      if (single)
        ...cable(at(0.06, 1.85), single: Side.right)
      else if (grip == Grip.vBar)
        ...cable(at(0.06, 1.85), grip: Grip.vBar)
      else ...[
        CableProp(at(0.06, 1.85), hands),
        BarbellProp(hands, plates: false, halfLength: 0.3 + 0.12 * width),
      ],
    ],
    view: single ? 40 : 24,
    tilt: 6,
  );
}

ExerciseMotion straightArmPulldown({Grip grip = Grip.bar}) {
  const legs = Limb(84, 98, s: 7);
  final rope = grip == Grip.rope;
  // A rope pulls the fists apart past the thighs.
  final up = Pose.sym(
    torso: -72,
    arms: Limb(-38, -38, s: rope ? 4 : 10),
    legs: legs,
  );
  final down = Pose.sym(
    torso: -72,
    arms: Limb(78, 78, s: rope ? 16 : 6, s2: rope ? 10 : 0),
    legs: legs,
  );
  return ExerciseMotion(
    poses: [up, down],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(0.85, 1.9), grip: grip),
    ],
    target: const {},
    view: 22,
  );
}

ExerciseMotion dbPullover() {
  const legs = Limb(8, 96, s: 14, s2: 10);
  const top = Pose.sym(
    torso: 180,
    arms: Limb(-82, -82, s: 6, s2: -6),
    legs: legs,
  );
  const back = Pose.sym(
    torso: 180,
    arms: Limb(-178, -172, s: 8, s2: -6),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [top, back],
    anchor: MotionAnchor.pelvis,
    anchorAt: benchAt,
    props: [
      const FloorProp(-0.02),
      ...flatBench(),
      const DumbbellProp(hands, neutral: true, size: 1.3),
    ],
    view: 24,
    tilt: 12,
  );
}

// ─── Rows ─────────────────────────────────────────────────────────────────────

ExerciseMotion hingeRow({
  Tool tool = Tool.barbell,
  double width = 1,
  bool underhand = false,
  bool pendlay = false,
}) {
  // Hinged with soft knees and near-vertical shins; a Pendlay row starts
  // flatter, from a deeper knee bend.
  final torso = pendlay ? -10.0 : -30.0;
  final legs = pendlay ? const Limb(44, 102, s: 6) : const Limb(58, 98, s: 6);
  final hang = Pose.sym(
    torso: torso,
    arms: Limb(90, 90, s: 8 * width),
    legs: legs,
    neck: -14,
  );
  final pulled = Pose.sym(
    torso: torso,
    arms: underhand
        ? const Limb(168, 92, s: 8, s2: 0)
        : Limb(162, 92, s: 18 * width, s2: 4),
    legs: legs,
    neck: -14,
  );
  return ExerciseMotion(
    poses: [hang, pulled],
    anchorAt: standAt,
    props: [floor, ...toolProps(tool)],
    view: 18,
    periodMs: 2200,
  );
}

ExerciseMotion landmineRow({bool single = false}) {
  const legs = Limb(76, 104, s: 12);
  final hang = Pose.sym(
    torso: -26,
    arms: const Limb(90, 90, s: 2),
    legs: legs,
    neck: -14,
  );
  final pulled = Pose.sym(
    torso: -26,
    arms: const Limb(160, 92, s: 6),
    legs: legs,
    neck: -14,
  );
  Vec3 grip(Skeleton s) => single ? s.rHand : s.hands;
  const pivot = Vec3(-1.0, 0.03, 0);
  Vec3 plateAt(Skeleton s) => grip(s) + (grip(s) - pivot).unit * 0.1;
  return ExerciseMotion(
    poses: single
        ? [
            hang.copyWith(leftArm: const Limb(80, 40, s: 6), lean: 6),
            pulled.copyWith(leftArm: const Limb(80, 40, s: 6), lean: 6),
          ]
        : [hang, pulled],
    anchorAt: standAt,
    props: [
      floor,
      LineProp((_) => pivot, plateAt),
      DiscProp(plateAt, radius: 0.11, facingForward: true),
    ],
    view: 24,
  );
}

ExerciseMotion singleArmDbRow() {
  const hang = Pose(
    torso: -4,
    leftArm: Limb(90, 90),
    rightArm: Limb(90, 90, s: 4),
    leftLeg: Limb(90, 180),
    rightLeg: Limb(96, 92, s: 12),
    leftFoot: 180,
    neck: -14,
  );
  final pulled = hang.copyWith(
    rightArm: const Limb(162, 92, s: 6, s2: 2),
    twist: 8,
  );
  return ExerciseMotion(
    poses: [hang, pulled],
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.9, 0),
    props: [
      floor,
      const BoxProp(Vec3(0.12, 0.42, -0.1), Vec3(0.55, 0.035, 0.16)),
      BeamProp(at(-0.3, 0.38, -0.1), at(-0.3, 0, -0.1)),
      BeamProp(at(0.55, 0.38, -0.1), at(0.55, 0, -0.1)),
      const DumbbellProp(rHand, neutral: true),
    ],
    hands: handOn(Side.left, at(0.5, 0.48, -0.16), pole: const Vec3(-1, 0, 0)),
    view: 22,
    tilt: 10,
  );
}

ExerciseMotion singleArmCableRow() {
  const legs = Pose(
    leftLeg: Limb(70, 100, s: 4),
    rightLeg: Limb(110, 85, s: 4),
  );
  final reach = legs.copyWith(
    torso: -76,
    leftArm: const Limb(80, 60, s: 8),
    rightArm: const Limb(-4, -4, s: 4),
    twist: -10,
  );
  final pulled = reach.copyWith(rightArm: const Limb(165, 8, s: 10), twist: 10);
  return ExerciseMotion(
    poses: [reach, pulled],
    anchorAt: standAt,
    props: [
      floor,
      ...cable(at(1.2, 1.15), single: Side.right),
    ],
    view: 20,
  );
}

ExerciseMotion seatedCableRow({Grip grip = Grip.vBar, bool wide = false}) {
  const legs = Limb(-12, 14, s: 10, s2: 4);
  final reach = Pose.sym(
    torso: -66,
    arms: Limb(2, 2, s: wide ? 18 : 6),
    legs: legs,
  );
  final pulled = Pose.sym(
    torso: -94,
    arms: Limb(170, 4, s: wide ? 40 : 12, s2: wide ? -8 : 0),
    legs: legs,
  );
  return ExerciseMotion(
    poses: [reach, pulled],
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.32, 0),
    props: [
      floor,
      const BoxProp(Vec3(-0.1, 0.25, 0), Vec3(0.45, 0.025, 0.13)),
      BeamProp(at(-0.1, 0.22), at(-0.1, 0)),
      BeamProp(at(1.02, 0.0), at(1.02, 0.36)),
      ...cable(at(1.15, 0.38), grip: grip == Grip.bar ? Grip.bar : Grip.vBar),
    ],
    view: 22,
    tilt: 8,
  );
}

ExerciseMotion chestSupportedRow() {
  const legs = Limb(100, 92, s: 8);
  const hang = Pose.sym(
    torso: -40,
    arms: Limb(90, 90, s: 6),
    legs: legs,
    neck: -20,
  );
  const pulled = Pose.sym(
    torso: -40,
    arms: Limb(165, 95, s: 16),
    legs: legs,
    neck: -20,
  );
  return ExerciseMotion(
    poses: const [hang, pulled],
    anchorAt: standAt,
    props: [
      floor,
      padAlong(const Vec3(0.24, 0.95, 0), -40, 0.7),
      BeamProp(at(0.45, 0.95), at(0.45, 0)),
      ...dumbbells,
    ],
    view: 22,
  );
}

ExerciseMotion machineRow() {
  const legs = Limb(0, 95, s: 10, s2: 4);
  const reach = Pose.sym(torso: -84, arms: Limb(4, 4, s: 10), legs: legs);
  const pulled = Pose.sym(
    torso: -92,
    arms: Limb(172, 6, s: 30, s2: -4),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [reach, pulled],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(),
      const BoxProp(Vec3(0.3, 1.02, 0), Vec3(0.04, 0.16, 0.14)),
      BeamProp(at(0.36, 0.85), at(0.36, 0)),
      LineProp(
        (s) => s.lHand + const Vec3(0, 0.07, 0),
        (s) => s.lHand - const Vec3(0, 0.07, 0),
      ),
      LineProp(
        (s) => s.rHand + const Vec3(0, 0.07, 0),
        (s) => s.rHand - const Vec3(0, 0.07, 0),
      ),
    ],
    view: 26,
  );
}

ExerciseMotion invertedRow() {
  const hang = Pose.sym(
    torso: -8,
    legs: Limb(172, 172, s: 3),
    foot: -82,
    arms: Limb(-90, -90, s: 14),
  );
  const pulled = Pose.sym(
    torso: -30,
    legs: Limb(150, 150, s: 3),
    foot: -60,
    arms: Limb(-90, -90, s: 14),
  );
  return ExerciseMotion(
    poses: const [hang, pulled],
    anchorAt: standAt,
    props: [
      floor,
      pullUpBar(0.86, x: 1.22),
      BeamProp(at(1.22, 0.86, -0.6), at(1.22, 0, -0.6)),
      BeamProp(at(1.22, 0.86, 0.6), at(1.22, 0, 0.6)),
    ],
    hands: Reach(
      (side) =>
          (_) => Vec3(1.22, 0.86, 0.24 * side.sign),
      pole: const Vec3(-1, -0.3, 0.6),
    ),
    view: 26,
    tilt: 6,
  );
}

// ─── Shrugs and hinges ────────────────────────────────────────────────────────

ExerciseMotion shrug(Tool? tool) {
  final down = Pose.sym(arms: Limb(90, 90, s: tool == Tool.dumbbell ? 10 : 12));
  return ExerciseMotion(
    poses: [down, down.copyWith(shrug: 1, neck: -4)],
    anchorAt: standAt,
    props: [
      floor,
      if (tool != null)
        ...toolProps(tool == Tool.dumbbell ? Tool.hammer : tool, railX: 0.18)
      else
        ...cable(at(0.45, 0.08)),
    ],
    view: tool == Tool.dumbbell ? -55 : 24,
    periodMs: 2000,
  );
}

ExerciseMotion deadlift({bool sumo = false}) {
  final start = sumo
      ? const Pose.sym(
          torso: -48,
          arms: Limb(90, 90, s: 4),
          legs: Limb(26, 100, s: 34, s2: 14),
          neck: -18,
        )
      : const Pose.sym(
          torso: -30,
          arms: Limb(90, 90, s: 10),
          legs: Limb(24, 110, s: 8),
          neck: -22,
        );
  final top = Pose.sym(
    arms: Limb(90, 90, s: sumo ? 4 : 10),
    legs: sumo ? const Limb(90, 90, s: 22, s2: 2) : const Limb(90, 90, s: 6),
  );
  return ExerciseMotion(
    poses: [start, top],
    anchorAt: standAt,
    props: const [floor, BarbellProp(hands, plateRadius: 0.19)],
    view: sumo ? -40 : 16,
    periodMs: 2800,
  );
}

ExerciseMotion romanianDeadlift({
  Tool tool = Tool.barbell,
  bool stiff = false,
}) {
  // A hinge from real joint angles: shins stay near vertical, the knees
  // soften about 20 degrees (a stiff-leg pull about 10) and hold, the hips
  // push straight back, and the torso tips to about 30 degrees above level.
  // Straight arms keep the bar on the front of the legs, so it slides from
  // mid-thigh to just below the knee.
  const top = Pose.sym(legs: Limb(86, 94, s: 6), neck: -4);
  final bottom = Pose.sym(
    torso: stiff ? -16 : -30,
    legs: stiff ? const Limb(76, 94, s: 6) : const Limb(60, 98, s: 6),
    neck: -14,
  );
  return ExerciseMotion(
    poses: [top, bottom],
    anchorAt: standAt,
    props: [floor, ...toolProps(tool, railX: 0.2)],
    hands: barAlongLegs(half: tool == Tool.barbell || tool == Tool.smith ? 0.21 : 0.17),
    view: 16,
    periodMs: 3200,
  );
}

ExerciseMotion goodMorning() {
  const top = Pose.sym();
  const bottom = Pose.sym(torso: -8, neck: -20);
  return ExerciseMotion(
    poses: const [top, bottom],
    anchorAt: standAt,
    props: const [floor, BarbellProp(onTraps)],
    balance: const Balance(shin: 6),
    hands: handsOn(onTraps, half: 0.27, pole: const Vec3(-0.5, -1, 0.4)),
    view: -26,
  );
}

ExerciseMotion backExtension({bool weighted = false}) {
  const legs = Limb(138, 138, s: 4);
  const top = Pose.sym(torso: -42, legs: legs, foot: 50);
  const bottom = Pose.sym(torso: 74, legs: legs, foot: 50, neck: 20);
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.pelvis,
    anchorAt: const Vec3(0, 0.95, 0),
    props: [
      floor,
      padAlong(const Vec3(0.06, 0.88, 0) + dirOf(48) * 0.02, 138, 0.34),
      BeamProp(at(-0.05, 0.8), at(-0.5, 0)),
      BeamProp(at(-0.5, 0.0), at(-0.62, 0.35)),
      if (weighted) const DiscProp(atChest, radius: 0.1, facingForward: true),
    ],
    hands: handsOn(atChest, half: 0.04, pole: const Vec3(0, -1, 1)),
    view: 20,
    tilt: 6,
  );
}
