import 'dart:math' as math;

import '../../models/exercise_motion.dart';

export '../../models/exercise_motion.dart';

/// Shared pieces for the exercise figures: body reference points,
/// equipment and grips. World units are about 1.08 m; the floor is y = 0,
/// the figure faces +x, and its right side is +z.

// ─── Placement ────────────────────────────────────────────────────────────────

/// Ankle height above the floor when standing.
const double ankleY = 0.05;

/// The ankles of a standing figure.
const standAt = Vec3(0, ankleY, 0);

/// The pelvis of a figure seated on a bench or machine seat.
const seatAt = Vec3(0, 0.5, 0);

/// Seat top under [seatAt].
const double seatTop = 0.45;

/// The pelvis of a figure lying on a flat bench.
const benchAt = Vec3(0, 0.47, 0);

/// The pelvis of a figure lying on the floor.
const floorAt = Vec3(0, 0.07, 0);

const floor = FloorProp(0);

// ─── Body reference points ────────────────────────────────────────────────────

Vec3 hands(Skeleton s) => s.hands;
Vec3 lHand(Skeleton s) => s.lHand;
Vec3 rHand(Skeleton s) => s.rHand;
Vec3 lAnkle(Skeleton s) => s.lAnkle;
Vec3 rAnkle(Skeleton s) => s.rAnkle;

/// Along the torso, from the pelvis toward the neck.
Vec3 torsoUp(Skeleton s) => (s.neck - s.pelvis).unit;

/// The way the chest faces, in the side plane.
Vec3 chestFront(Skeleton s) {
  final d = torsoUp(s);
  return Vec3(d.y, -d.x, 0);
}

/// On the upper back, under the neck: a back-squat bar.
Vec3 onTraps(Skeleton s) => s.neck - chestFront(s) * 0.07 - torsoUp(s) * 0.03;

/// In front of the collarbones: a front-squat bar.
Vec3 frontRack(Skeleton s) => s.neck + chestFront(s) * 0.1 - torsoUp(s) * 0.02;

/// In front of the sternum: a goblet weight, crossed arms.
Vec3 atChest(Skeleton s) => s.neck + chestFront(s) * 0.13 - torsoUp(s) * 0.13;

/// Across the front of the hips: a hip-thrust bar.
Vec3 atHips(Skeleton s) => s.pelvis + chestFront(s) * 0.12;

/// Straight arms holding a bar that rides the front of the legs (RDLs,
/// stiff-leg deadlifts): each hand goes where an arm's length from its
/// shoulder meets the front of its own leg, [clearance] in front of the
/// bone. Standing tall that is mid-thigh; hinged over, below the knee.
Reach barAlongLegs({double half = 0.2, double clearance = 0.085}) => Reach(
  (side) => (s) {
    final shoulder = s.shoulder(side);
    const reach = Body.upperArm + Body.forearm - 0.004;
    final hip = s.hip(side), knee = s.knee(side), ankle = s.ankle(side);
    Vec3 onLeg(Vec3 a, Vec3 b, double t) {
      final d = (b - a).unit;
      // The front of the leg: its direction turned a quarter turn forward.
      final front = Vec3(-d.y, d.x, 0).unit;
      final p = Vec3.lerp(a, b, t) + front * clearance;
      return Vec3(p.x, p.y, half * side.sign);
    }

    Vec3? last;
    for (var i = 0; i <= 40; i++) {
      final t = i / 40;
      final p = t < 0.5 ? onLeg(hip, knee, t * 2) : onLeg(knee, ankle, t * 2 - 1);
      if ((p - shoulder).length >= reach) return p;
      last = p;
    }
    return last!;
  },
  pole: const Vec3(-1, 0, 0.2),
);

/// Both hands on a bar at [at], [half] apart from the midline.
Reach handsOn(
  PointOf at, {
  double half = 0.24,
  Vec3 pole = const Vec3(0, -1, 0.4),
}) => Reach(
  (side) =>
      (s) => at(s) + Vec3(0, 0, half * side.sign),
  pole: pole,
);

/// One hand on [at]; the other arm stays as posed.
Reach handOn(Side which, PointOf at, {Vec3 pole = const Vec3(0, -1, 0.4)}) =>
    Reach((side) => side == which ? at : null, pole: pole);

/// Feet planted on fixed floor points [x] ahead and [half] apart.
Reach feetAt(
  double x, {
  double y = ankleY,
  double half = 0.12,
  Vec3 pole = const Vec3(1, 0.4, 0.2),
}) => Reach(
  (side) =>
      (_) => Vec3(x, y, half * side.sign),
  pole: pole,
);

PointOf at(double x, double y, [double z = 0]) =>
    (_) => Vec3(x, y, z);

/// A direction in the side plane from a screen-style angle (0 forward,
/// 90 down, -90 up), for placing equipment along a body line.
Vec3 dirOf(double a) =>
    Vec3(math.cos(a * math.pi / 180), -math.sin(a * math.pi / 180), 0);

// ─── Equipment ────────────────────────────────────────────────────────────────

/// A pad of [length] (and [halfWidth]) lying along direction [a] from
/// [from], with its top surface on that line.
BoxProp padAlong(
  Vec3 from,
  double a,
  double length, {
  double halfWidth = 0.13,
  double thick = 0.035,
}) {
  final d = dirOf(a);
  final down = Vec3(d.y, -d.x, 0); // right-hand normal of d in x-y
  final n = down.y > 0 ? down * -1 : down; // the side facing up
  final center = from + d * (length / 2) - n * thick;
  final pitch = math.atan2(d.y, d.x) * 180 / math.pi;
  return BoxProp(center, Vec3(length / 2, thick, halfWidth), pitch: pitch);
}

/// A flat bench with legs: pad top at [top], from [x0] to [x1].
List<Prop> flatBench({
  double x0 = -0.78,
  double x1 = 0.22,
  double top = 0.42,
}) => [
  BoxProp(
    Vec3((x0 + x1) / 2, top - 0.035, 0),
    Vec3((x1 - x0) / 2, 0.035, 0.13),
  ),
  BeamProp(at(x0 + 0.12, top - 0.07), at(x0 + 0.12, 0)),
  BeamProp(at(x1 - 0.12, top - 0.07), at(x1 - 0.12, 0)),
];

/// A seat under [seatAt] on one post, optionally with a back pad leaning
/// back at [backAngle] (screen angle of the pad from the seat, e.g. -95).
List<Prop> seat({double? backAngle, double x = 0, double width = 0.17}) => [
  BoxProp(Vec3(x, seatTop - 0.03, 0), Vec3(width, 0.03, 0.15)),
  BeamProp(at(x, seatTop - 0.06), at(x, 0)),
  if (backAngle != null) padAlong(Vec3(x - 0.1, seatTop, 0), backAngle, 0.62),
];

/// An adjustable bench: a seat under the pelvis and a back pad along the
/// torso at [incline] degrees above flat. [pelvis] is where the figure's
/// pelvis sits.
List<Prop> inclineBench(double incline, {Vec3 pelvis = benchAt}) {
  final a = 180 + incline;
  final d = dirOf(a);
  final n = Vec3(-d.y, d.x, 0).y < 0 ? Vec3(d.y, -d.x, 0) : Vec3(-d.y, d.x, 0);
  // Back pad sits just under the torso line.
  final start = pelvis - n * 0.06 + d * 0.04;
  final top = pelvis.y - 0.05;
  return [
    BoxProp(Vec3(pelvis.x + 0.1, top - 0.03, 0), const Vec3(0.2, 0.03, 0.13)),
    padAlong(start, a, 0.62),
    BeamProp(at(pelvis.x + 0.05, top - 0.06), at(pelvis.x + 0.05, 0)),
    BeamProp(at(pelvis.x - 0.4, top - 0.06), at(pelvis.x - 0.4, 0)),
  ];
}

/// Smith machine rails beside the figure at [x].
List<Prop> smithRails({double x = 0, double height = 1.75}) => [
  BeamProp(at(x, 0, -0.62), at(x, height, -0.62)),
  BeamProp(at(x, 0, 0.62), at(x, height, 0.62)),
];

/// A pull-up bar at height [y], [half] wide.
BeamProp pullUpBar(double y, {double half = 0.55, double x = 0}) =>
    BeamProp(at(x, y, -half), at(x, y, half), width: 0.03);

/// A barbell with plates in both hands.
const barbell = BarbellProp(hands);

/// A bar without plates: EZ bar, cable bar, Smith bar seen without plates.
const emptyBar = BarbellProp(hands, plates: false, halfLength: 0.4);

/// A dumbbell in each hand.
const dumbbells = [DumbbellProp(lHand), DumbbellProp(rHand)];
const hammerDumbbells = [
  DumbbellProp(lHand, neutral: true),
  DumbbellProp(rHand, neutral: true),
];

/// How a cable attaches to the hands.
enum Grip { single, bar, vBar, rope, both }

/// A cable from a pulley at [pulley] to the hands, with the handle [grip].
/// [single] puts it in one hand only.
List<Prop> cable(PointOf pulley, {Grip grip = Grip.bar, Side? single}) {
  if (single != null) {
    final h = single == Side.left ? lHand : rHand;
    return [CableProp(pulley, h)];
  }
  return switch (grip) {
    Grip.single ||
    Grip.both => [CableProp(pulley, lHand), CableProp(pulley, rHand)],
    Grip.bar => [CableProp(pulley, hands, handleWidth: 0.26)],
    Grip.vBar => [CableProp(pulley, hands, handleWidth: 0.06)],
    Grip.rope => [RopeProp(pulley)],
  };
}

/// Cables from two pulleys, one per side, [half] apart at [x], [y].
List<Prop> twinCables(double x, double y, {double half = 0.85}) => [
  CableProp(at(x, y, -half), lHand),
  CableProp(at(x, y, half), rHand),
];
