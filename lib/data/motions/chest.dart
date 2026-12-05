import 'common.dart';

/// Chest: presses, flys, dips and push-ups.
final Map<String, ExerciseMotion> chestMotions = {
  'bench_press': lyingPress(),
  'wide_grip_bench_press': lyingPress(grip: 1.6),
  'db_bench_press': lyingPress(tool: Tool.dumbbell),
  'neutral_grip_db_bench_press': lyingPress(tool: Tool.hammer),
  'smith_machine_bench_press': lyingPress(tool: Tool.smith),
  'incline_bench_press': lyingPress(incline: 35),
  'incline_db_bench_press': lyingPress(incline: 35, tool: Tool.dumbbell),
  'smith_machine_incline_bench_press': lyingPress(
    incline: 35,
    tool: Tool.smith,
  ),
  'decline_bench_press': lyingPress(incline: -15),
  'machine_chest_press': machineChestPress(),
  'db_flys': dbFly(),
  'cable_flys': cableFly(),
  'low_to_high_cable_flys': cableFly(low: true),
  'pec_deck': pecDeck(),
  'dips': dips(),
  'weighted_dips': dips(weighted: true),
  'push_ups': pushUp(),
  'wide_grip_push_ups': pushUp(half: 0.33),
  // Triceps-focused lying presses live here too, since they share the
  // pattern.
  'close_grip_bench_press': lyingPress(grip: 0.5, tucked: true),
  'smith_machine_close_grip_bench_press': lyingPress(
    grip: 0.5,
    tucked: true,
    tool: Tool.smith,
  ),
  'jm_press': jmPress(),
  'diamond_push_ups': pushUp(half: 0.05, tucked: true),
};

/// What the hands hold.
enum Tool { barbell, dumbbell, hammer, smith, ezBar }

List<Prop> toolProps(Tool tool, {double railX = 0, double railHeight = 1.75}) =>
    switch (tool) {
      Tool.barbell => const [barbell],
      Tool.dumbbell => dumbbells,
      Tool.hammer => hammerDumbbells,
      Tool.smith => [...smithRails(x: railX, height: railHeight), barbell],
      Tool.ezBar => const [
        BarbellProp(hands, halfLength: 0.42, plateRadius: 0.08),
      ],
    };

/// Pressing up from the chest, lying on a bench. [incline] tilts the back
/// (negative for decline); [grip] scales hand width; [tucked] keeps the
/// elbows in (close grip).
ExerciseMotion lyingPress({
  double incline = 0,
  Tool tool = Tool.barbell,
  double grip = 1,
  bool tucked = false,
}) {
  final torso = 180 + incline;
  final up = -90 + incline;
  final db = tool == Tool.dumbbell || tool == Tool.hammer;
  final decline = incline < 0;
  final legs = decline
      ? const Limb(-28, 72, s: 10, s2: 6)
      : const Limb(8, 96, s: 14, s2: 10);
  final top = Pose.sym(
    torso: torso,
    arms: Limb(up, up, s: db ? 5 : 11 * grip, s2: db ? 2 : 4 * grip),
    legs: legs,
  );
  final bottom = Pose.sym(
    torso: torso,
    arms: tucked
        ? Limb(52 + incline, up, s: 26, s2: 6)
        : Limb(
            74 + incline,
            up,
            s: db ? 68 : 58 + 4 * grip,
            s2: db ? 4 : 8 * grip,
          ),
    legs: legs,
  );
  final pelvis = incline > 0 ? seatAt : benchAt;
  return ExerciseMotion(
    poses: [top, bottom],
    anchor: MotionAnchor.pelvis,
    anchorAt: pelvis,
    props: [
      const FloorProp(-0.02),
      if (incline == 0) ...flatBench(),
      if (incline > 0) ...inclineBench(incline, pelvis: pelvis),
      if (decline) ...[
        padAlong(pelvis + const Vec3(0.12, -0.05, 0), torso, 0.95),
        BeamProp(at(-0.1, 0.38), at(-0.1, 0)),
        DiscProp((s) => s.ankles + const Vec3(-0.02, -0.06, 0), radius: 0.04),
      ],
      ...toolProps(tool, railX: -0.5, railHeight: 1.3),
    ],
    view: 28,
    tilt: 14,
  );
}

ExerciseMotion jmPress() {
  const legs = Limb(8, 96, s: 14, s2: 10);
  const top = Pose.sym(torso: 180, arms: Limb(-90, -90, s: 6), legs: legs);
  const bottom = Pose.sym(
    torso: 180,
    arms: Limb(-28, -150, s: 14, s2: -4),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.pelvis,
    anchorAt: benchAt,
    props: [const FloorProp(-0.02), ...flatBench(), barbell],
    view: 24,
    tilt: 12,
  );
}

ExerciseMotion machineChestPress() {
  const legs = Limb(0, 95, s: 10, s2: 4);
  const start = Pose.sym(
    torso: -98,
    arms: Limb(175, 2, s: 58, s2: -6),
    legs: legs,
  );
  const end = Pose.sym(torso: -98, arms: Limb(0, 0, s: 12, s2: 2), legs: legs);
  return ExerciseMotion(
    poses: const [start, end],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [
      floor,
      ...seat(backAngle: -98),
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

ExerciseMotion dbFly() {
  const legs = Limb(8, 96, s: 14, s2: 10);
  const top = Pose.sym(
    torso: 180,
    arms: Limb(-90, -90, s: 5, s2: 0),
    legs: legs,
  );
  const bottom = Pose.sym(
    torso: 180,
    arms: Limb(90, -90, s: 76, s2: 64),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.pelvis,
    anchorAt: benchAt,
    props: [const FloorProp(-0.02), ...flatBench(), ...hammerDumbbells],
    view: 62,
    tilt: 22,
  );
}

ExerciseMotion cableFly({bool low = false}) {
  const legs = Limb(90, 90, s: 8, s2: 2);
  final start = Pose.sym(
    torso: -80,
    arms: low
        ? const Limb(60, 50, s: 62, s2: 55)
        : const Limb(10, 10, s: 72, s2: 62),
    legs: legs,
  );
  final end = Pose.sym(
    torso: -80,
    arms: low
        ? const Limb(-28, -32, s: -2, s2: -6)
        : const Limb(42, 40, s: -2, s2: -8),
    legs: legs,
  );
  return ExerciseMotion(
    poses: [start, end],
    anchorAt: standAt,
    props: [floor, ...twinCables(0.05, low ? 0.25 : 1.85, half: 0.95)],
    view: -52,
    tilt: 6,
  );
}

ExerciseMotion pecDeck() {
  const legs = Limb(0, 95, s: 10, s2: 4);
  const open = Pose.sym(torso: -92, arms: Limb(0, -90, s: 84), legs: legs);
  const shut = Pose.sym(torso: -92, arms: Limb(0, -90, s: 14), legs: legs);
  return ExerciseMotion(
    poses: const [open, shut],
    anchor: MotionAnchor.pelvis,
    anchorAt: seatAt,
    props: [floor, ...seat(backAngle: -94)],
    view: -55,
    tilt: 8,
  );
}

ExerciseMotion dips({bool weighted = false}) {
  const legs = Limb(100, 140, s: 4);
  const top = Pose.sym(torso: -84, arms: Limb(90, 90, s: 12), legs: legs);
  const bottom = Pose.sym(
    torso: -66,
    arms: Limb(168, 84, s: 20, s2: -4),
    legs: legs,
  );
  return ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.hands,
    anchorAt: const Vec3(0, 1.08, 0),
    props: [
      floor,
      for (final z in [-0.19, 0.19]) ...[
        BeamProp(at(-0.4, 1.06, z), at(0.35, 1.06, z)),
        BeamProp(at(0.3, 1.06, z), at(0.3, 0, z)),
      ],
      if (weighted) ...[
        LineProp((s) => s.pelvis, (s) => s.pelvis + const Vec3(0.04, -0.24, 0)),
        DiscProp(
          (s) => s.pelvis + const Vec3(0.04, -0.3, 0),
          radius: 0.09,
          facingForward: true,
        ),
      ],
    ],
    view: 30,
    periodMs: 2400,
  );
}

/// A push-up with the toes and hands planted. [half] is the hand spacing.
ExerciseMotion pushUp({double half = 0.2, bool tucked = false}) {
  const top = Pose.sym(
    torso: -22,
    arms: Limb(90, 90, s: 10),
    legs: Limb(158, 158, s: 3),
    foot: 100,
    neck: 6,
  );
  const bottom = Pose.sym(
    torso: -7,
    arms: Limb(150, 90, s: 40),
    legs: Limb(173, 173, s: 3),
    foot: 100,
    neck: 6,
  );
  final base = ExerciseMotion(
    poses: const [top, bottom],
    anchor: MotionAnchor.toes,
    anchorAt: const Vec3(0, 0.01, 0),
    props: const [floor],
    view: 22,
    tilt: 10,
    periodMs: 2200,
  );
  final s0 = base.skeletonAt(0);
  final x = s0.shoulders.x;
  return base.copyWith(
    hands: Reach(
      (side) =>
          (_) => Vec3(x, 0.03, half * side.sign),
      pole: tucked ? const Vec3(-1, 0, 0.25) : const Vec3(-0.7, 0, 0.8),
    ),
  );
}
