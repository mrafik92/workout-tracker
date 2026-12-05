import 'dart:math' as math;

/// The data and the maths behind the exercise figures
/// (docs/specs/2026-12-04-exercise-motion.md).
///
/// A figure is a stick skeleton in 3D. Each limb segment points in a
/// direction given by two angles, so poses stay easy to write by hand:
///
/// * `a`: the angle in the side (sagittal) plane, in degrees, measured the
///   way a screen draws it when the figure faces right: 0 is forward, 90 is
///   straight down, -90 (or 270) is straight up, 180 is backward.
/// * `s`: the splay out to the limb's own side, in degrees. 0 keeps the
///   limb in the side plane, 90 points it straight out sideways, and a
///   negative value crosses it in front of the body.
///
/// World axes: x forward (the way the figure faces), y up, z to the
/// figure's right. A [ExerciseMotion] lists keyframe [Pose]s, the
/// equipment ([Prop]s), the joint that stays put ([MotionAnchor]) and the
/// camera angle. [ExerciseMotion.skeletonAt] solves one moment of the loop
/// into 3D points; the painter projects and draws them.

// ─── Vectors ──────────────────────────────────────────────────────────────────

class Vec3 {
  final double x, y, z;
  const Vec3(this.x, this.y, this.z);

  static const zero = Vec3(0, 0, 0);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);

  double get length => math.sqrt(x * x + y * y + z * z);

  Vec3 get unit {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }

  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  static Vec3 lerp(Vec3 a, Vec3 b, double t) => a + (b - a) * t;

  @override
  String toString() =>
      'Vec3(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}, '
      '${z.toStringAsFixed(3)})';
}

double _rad(double deg) => deg * math.pi / 180;

/// The direction of a segment from its two angles (see the file comment).
/// [side] is +1 for the right side, -1 for the left, 0 for the midline.
Vec3 segmentDirection(double a, double s, int side) {
  final bx = math.cos(_rad(a));
  final by = -math.sin(_rad(a));
  final cs = math.cos(_rad(s));
  return Vec3(bx * cs, by * cs, math.sin(_rad(s)) * side);
}

/// Rotates [v] about the unit axis [k] by [deg] degrees (Rodrigues).
Vec3 rotateAbout(Vec3 v, Vec3 k, double deg) {
  if (deg == 0) return v;
  final t = _rad(deg);
  final c = math.cos(t), s = math.sin(t);
  return v * c + k.cross(v) * s + k * (k.dot(v) * (1 - c));
}

// ─── Body ─────────────────────────────────────────────────────────────────────

/// Segment lengths, in units of roughly a 1.75 m person.
abstract final class Body {
  static const torso = 0.50;
  static const neck = 0.08;
  static const headRadius = 0.085;
  static const shoulderHalf = 0.12;
  static const hipHalf = 0.08;
  static const upperArm = 0.29;
  static const forearm = 0.27;
  static const thigh = 0.44;
  static const shin = 0.43;
  static const foot = 0.13;
}

enum Side {
  left(-1),
  right(1);

  const Side(this.sign);
  final int sign;
}

/// Which part of the body a [ExerciseMotion] marks as the target, drawn in
/// the accent colour.
enum BodyPart { torso, upperArms, forearms, thighs, shins, neck }

/// A two-segment limb: the upper segment ([a], [s]) and the lower one
/// ([a2], [s2]). For an arm that is upper arm and forearm, for a leg thigh
/// and shin.
class Limb {
  final double a, s, a2, s2;
  const Limb(this.a, this.a2, {this.s = 0, this.s2 = 0});

  /// Arm hanging straight down.
  static const hang = Limb(90, 90);

  /// Leg standing straight.
  static const stand = Limb(90, 90);

  Limb copyWith({double? a, double? s, double? a2, double? s2}) =>
      Limb(a ?? this.a, a2 ?? this.a2, s: s ?? this.s, s2: s2 ?? this.s2);

  static Limb lerp(Limb x, Limb y, double t) => Limb(
    _l(x.a, y.a, t),
    _l(x.a2, y.a2, t),
    s: _l(x.s, y.s, t),
    s2: _l(x.s2, y.s2, t),
  );
}

double _l(double a, double b, double t) => a + (b - a) * t;

/// One body position. Angles in degrees (see the file comment).
class Pose {
  /// Torso direction from the pelvis to the base of the neck, and its
  /// sideways bend toward the figure's right ([lean] > 0).
  final double torso;
  final double lean;

  /// Rotation of the shoulder line about the torso, degrees. Positive turns
  /// the right shoulder backward.
  final double twist;

  /// Head pitch relative to the torso: positive tucks the chin.
  final double neck;

  /// Shoulders lifted toward the ears, 0–1 (a shrug).
  final double shrug;

  final Limb leftArm, rightArm, leftLeg, rightLeg;

  /// Foot angles in the side plane (0 points the toes forward).
  final double leftFoot, rightFoot;

  /// The whole body turned about the vertical axis (positive turns the
  /// figure to face away from a side-on camera), and rolled about its
  /// forward axis (positive lies it on its right side).
  final double yaw, roll;

  const Pose({
    this.torso = -90,
    this.lean = 0,
    this.twist = 0,
    this.neck = 0,
    this.shrug = 0,
    this.leftArm = Limb.hang,
    this.rightArm = Limb.hang,
    this.leftLeg = Limb.stand,
    this.rightLeg = Limb.stand,
    this.leftFoot = 0,
    this.rightFoot = 0,
    this.yaw = 0,
    this.roll = 0,
  });

  /// The same angles for both arms and both legs.
  const Pose.sym({
    this.torso = -90,
    this.lean = 0,
    this.twist = 0,
    this.neck = 0,
    this.shrug = 0,
    Limb arms = Limb.hang,
    Limb legs = Limb.stand,
    double foot = 0,
    this.yaw = 0,
    this.roll = 0,
  }) : leftArm = arms,
       rightArm = arms,
       leftLeg = legs,
       rightLeg = legs,
       leftFoot = foot,
       rightFoot = foot;

  Pose copyWith({
    double? torso,
    double? lean,
    double? twist,
    double? neck,
    double? shrug,
    Limb? arms,
    Limb? legs,
    Limb? leftArm,
    Limb? rightArm,
    Limb? leftLeg,
    Limb? rightLeg,
    double? foot,
    double? leftFoot,
    double? rightFoot,
    double? yaw,
    double? roll,
  }) => Pose(
    torso: torso ?? this.torso,
    lean: lean ?? this.lean,
    twist: twist ?? this.twist,
    neck: neck ?? this.neck,
    shrug: shrug ?? this.shrug,
    leftArm: leftArm ?? arms ?? this.leftArm,
    rightArm: rightArm ?? arms ?? this.rightArm,
    leftLeg: leftLeg ?? legs ?? this.leftLeg,
    rightLeg: rightLeg ?? legs ?? this.rightLeg,
    leftFoot: leftFoot ?? foot ?? this.leftFoot,
    rightFoot: rightFoot ?? foot ?? this.rightFoot,
    yaw: yaw ?? this.yaw,
    roll: roll ?? this.roll,
  );

  /// Left and right swapped: for single-side and alternating moves.
  Pose get mirrored => Pose(
    torso: torso,
    lean: -lean,
    twist: -twist,
    neck: neck,
    shrug: shrug,
    leftArm: rightArm,
    rightArm: leftArm,
    leftLeg: rightLeg,
    rightLeg: leftLeg,
    leftFoot: rightFoot,
    rightFoot: leftFoot,
    yaw: -yaw,
    roll: -roll,
  );

  static Pose lerp(Pose x, Pose y, double t) => Pose(
    torso: _l(x.torso, y.torso, t),
    lean: _l(x.lean, y.lean, t),
    twist: _l(x.twist, y.twist, t),
    neck: _l(x.neck, y.neck, t),
    shrug: _l(x.shrug, y.shrug, t),
    leftArm: Limb.lerp(x.leftArm, y.leftArm, t),
    rightArm: Limb.lerp(x.rightArm, y.rightArm, t),
    leftLeg: Limb.lerp(x.leftLeg, y.leftLeg, t),
    rightLeg: Limb.lerp(x.rightLeg, y.rightLeg, t),
    leftFoot: _l(x.leftFoot, y.leftFoot, t),
    rightFoot: _l(x.rightFoot, y.rightFoot, t),
    yaw: _l(x.yaw, y.yaw, t),
    roll: _l(x.roll, y.roll, t),
  );
}

/// The solved 3D points of one [Pose], before the anchor offset.
class Skeleton {
  final Vec3 pelvis, neck, head;
  final Vec3 lShoulder, rShoulder, lHip, rHip;
  final Vec3 lElbow, rElbow, lHand, rHand;
  final Vec3 lKnee, rKnee, lAnkle, rAnkle, lToe, rToe;

  const Skeleton({
    required this.pelvis,
    required this.neck,
    required this.head,
    required this.lShoulder,
    required this.rShoulder,
    required this.lHip,
    required this.rHip,
    required this.lElbow,
    required this.rElbow,
    required this.lHand,
    required this.rHand,
    required this.lKnee,
    required this.rKnee,
    required this.lAnkle,
    required this.rAnkle,
    required this.lToe,
    required this.rToe,
  });

  factory Skeleton.solve(Pose p) {
    // Torso and the shoulder line.
    final torsoDir = segmentDirection(p.torso, p.lean, 1);
    const pelvis = Vec3.zero;
    final neck = pelvis + torsoDir * Body.torso;
    // The shoulder axis is the body's right (+z) made perpendicular to the
    // torso, then twisted about it.
    var across = const Vec3(0, 0, 1);
    across = (across - torsoDir * across.dot(torsoDir)).unit;
    final shoulderAxis = rotateAbout(across, torsoDir, -p.twist);
    final headDir = rotateAbout(torsoDir, across, -p.neck);
    final head = neck + headDir * (Body.neck + Body.headRadius);
    final lift = torsoDir * (0.07 * p.shrug);
    final lShoulder = neck - shoulderAxis * Body.shoulderHalf + lift;
    final rShoulder = neck + shoulderAxis * Body.shoulderHalf + lift;
    final lHip = pelvis - across * Body.hipHalf;
    final rHip = pelvis + across * Body.hipHalf;

    Vec3 seg(Vec3 from, double a, double s, int side, double len) =>
        from + segmentDirection(a, s, side) * len;

    final lElbow = seg(lShoulder, p.leftArm.a, p.leftArm.s, -1, Body.upperArm);
    final rElbow = seg(rShoulder, p.rightArm.a, p.rightArm.s, 1, Body.upperArm);
    final lHand = seg(lElbow, p.leftArm.a2, p.leftArm.s2, -1, Body.forearm);
    final rHand = seg(rElbow, p.rightArm.a2, p.rightArm.s2, 1, Body.forearm);
    final lKnee = seg(lHip, p.leftLeg.a, p.leftLeg.s, -1, Body.thigh);
    final rKnee = seg(rHip, p.rightLeg.a, p.rightLeg.s, 1, Body.thigh);
    final lAnkle = seg(lKnee, p.leftLeg.a2, p.leftLeg.s2, -1, Body.shin);
    final rAnkle = seg(rKnee, p.rightLeg.a2, p.rightLeg.s2, 1, Body.shin);
    final lToe = seg(lAnkle, p.leftFoot, 0, -1, Body.foot);
    final rToe = seg(rAnkle, p.rightFoot, 0, 1, Body.foot);

    var s = Skeleton(
      pelvis: pelvis,
      neck: neck,
      head: head,
      lShoulder: lShoulder,
      rShoulder: rShoulder,
      lHip: lHip,
      rHip: rHip,
      lElbow: lElbow,
      rElbow: rElbow,
      lHand: lHand,
      rHand: rHand,
      lKnee: lKnee,
      rKnee: rKnee,
      lAnkle: lAnkle,
      rAnkle: rAnkle,
      lToe: lToe,
      rToe: rToe,
    );
    if (p.roll != 0) {
      s = s.map((v) => rotateAbout(v, const Vec3(1, 0, 0), p.roll));
    }
    if (p.yaw != 0) {
      s = s.map((v) => rotateAbout(v, const Vec3(0, 1, 0), p.yaw));
    }
    return s;
  }

  Skeleton map(Vec3 Function(Vec3) f) => Skeleton(
    pelvis: f(pelvis),
    neck: f(neck),
    head: f(head),
    lShoulder: f(lShoulder),
    rShoulder: f(rShoulder),
    lHip: f(lHip),
    rHip: f(rHip),
    lElbow: f(lElbow),
    rElbow: f(rElbow),
    lHand: f(lHand),
    rHand: f(rHand),
    lKnee: f(lKnee),
    rKnee: f(rKnee),
    lAnkle: f(lAnkle),
    rAnkle: f(rAnkle),
    lToe: f(lToe),
    rToe: f(rToe),
  );

  /// This skeleton with one arm (or leg) replaced: [mid] is the elbow or
  /// knee, [end] the hand or ankle. A leg keeps its foot's direction.
  Skeleton withLimb(
    Side side, {
    required bool arm,
    required Vec3 mid,
    required Vec3 end,
  }) {
    final left = side == Side.left;
    final toeOffset = left ? lToe - lAnkle : rToe - rAnkle;
    return Skeleton(
      pelvis: pelvis,
      neck: neck,
      head: head,
      lShoulder: lShoulder,
      rShoulder: rShoulder,
      lHip: lHip,
      rHip: rHip,
      lElbow: arm && left ? mid : lElbow,
      rElbow: arm && !left ? mid : rElbow,
      lHand: arm && left ? end : lHand,
      rHand: arm && !left ? end : rHand,
      lKnee: !arm && left ? mid : lKnee,
      rKnee: !arm && !left ? mid : rKnee,
      lAnkle: !arm && left ? end : lAnkle,
      rAnkle: !arm && !left ? end : rAnkle,
      lToe: !arm && left ? end + toeOffset : lToe,
      rToe: !arm && !left ? end + toeOffset : rToe,
    );
  }

  /// This skeleton with the pelvis and everything above it moved by [d];
  /// the knees and feet stay.
  Skeleton shiftUpper(Vec3 d) => Skeleton(
    pelvis: pelvis + d,
    neck: neck + d,
    head: head + d,
    lShoulder: lShoulder + d,
    rShoulder: rShoulder + d,
    lHip: lHip + d,
    rHip: rHip + d,
    lElbow: lElbow + d,
    rElbow: rElbow + d,
    lHand: lHand + d,
    rHand: rHand + d,
    lKnee: lKnee,
    rKnee: rKnee,
    lAnkle: lAnkle,
    rAnkle: rAnkle,
    lToe: lToe,
    rToe: rToe,
  );

  Vec3 get hands => Vec3.lerp(lHand, rHand, 0.5);
  Vec3 get ankles => Vec3.lerp(lAnkle, rAnkle, 0.5);
  Vec3 get shoulders => Vec3.lerp(lShoulder, rShoulder, 0.5);
  Vec3 get knees => Vec3.lerp(lKnee, rKnee, 0.5);
  Vec3 hand(Side s) => s == Side.left ? lHand : rHand;
  Vec3 elbow(Side s) => s == Side.left ? lElbow : rElbow;
  Vec3 shoulder(Side s) => s == Side.left ? lShoulder : rShoulder;
  Vec3 ankle(Side s) => s == Side.left ? lAnkle : rAnkle;
  Vec3 knee(Side s) => s == Side.left ? lKnee : rKnee;
  Vec3 hip(Side s) => s == Side.left ? lHip : rHip;
  Vec3 toe(Side s) => s == Side.left ? lToe : rToe;

  /// The heel: a little behind the ankle, along the foot.
  Vec3 heel(Side s) => ankle(s) - (toe(s) - ankle(s)) * 0.25;
}

/// The joint that stays fixed while the rest of the body moves: the feet
/// on the floor, the pelvis on a seat, the hands on a pull-up bar.
enum MotionAnchor {
  feet,
  pelvis,
  hands,
  shoulders,
  knees,
  leftFoot,
  rightFoot,
  leftHand,
  rightHand,
  toes,
  head;

  Vec3 of(Skeleton s) => switch (this) {
    MotionAnchor.feet => s.ankles,
    MotionAnchor.pelvis => s.pelvis,
    MotionAnchor.hands => s.hands,
    MotionAnchor.shoulders => s.shoulders,
    MotionAnchor.knees => s.knees,
    MotionAnchor.leftFoot => s.lAnkle,
    MotionAnchor.rightFoot => s.rAnkle,
    MotionAnchor.leftHand => s.lHand,
    MotionAnchor.rightHand => s.rHand,
    MotionAnchor.toes => Vec3.lerp(s.lToe, s.rToe, 0.5),
    MotionAnchor.head => s.head,
  };
}

// ─── Equipment ────────────────────────────────────────────────────────────────

/// A point a [Prop] hangs on: fixed in the world, or carried by the body.
typedef PointOf = Vec3 Function(Skeleton s);

/// Points that also move with the loop phase `t` (0–1): a turning jump
/// rope, a wave running down a battle rope.
typedef PointsAt = List<Vec3> Function(Skeleton s, double t);

/// The equipment drawn around the figure. Every prop is a few simple
/// shapes, solved in world space each frame.
sealed class Prop {
  const Prop();
}

/// The floor, as a line under the figure at height [y].
class FloorProp extends Prop {
  final double y;
  const FloorProp(this.y);
}

/// A solid box (bench pad, seat, plyo box, machine pad): [center] and
/// half-extents [half]. [pitch] tilts it about the z axis (an incline
/// bench), in degrees, positive raising its front.
class BoxProp extends Prop {
  final Vec3 center, half;
  final double pitch;

  /// Draw only the outline (a frame), not a fill.
  final bool frame;
  const BoxProp(this.center, this.half, {this.pitch = 0, this.frame = false});
}

/// A straight bar between two fixed points: a pull-up bar, a rack upright,
/// a machine post. [width] in world units.
class BeamProp extends Prop {
  final PointOf from, to;
  final double width;
  const BeamProp(this.from, this.to, {this.width = 0.025});
}

/// A barbell along the body's left-right axis, centred on [at]. [plates]
/// false draws an empty bar (EZ bar, cable bar, Smith bar without plates).
class BarbellProp extends Prop {
  final PointOf at;
  final double halfLength;
  final bool plates;
  final double plateRadius;
  const BarbellProp(
    this.at, {
    this.halfLength = 0.55,
    this.plates = true,
    this.plateRadius = 0.11,
  });
}

/// A dumbbell in a hand. [neutral] turns the handle front to back
/// (a hammer grip) instead of across.
class DumbbellProp extends Prop {
  final PointOf at;
  final bool neutral;
  final double size;
  const DumbbellProp(this.at, {this.neutral = false, this.size = 1});
}

/// A weight held against the body (a plate, a kettlebell, a ball): a disc
/// of [radius] at [at].
class DiscProp extends Prop {
  final PointOf at;
  final double radius;

  /// Disc facing forward (a plate held at the chest) instead of sideways.
  final bool facingForward;
  const DiscProp(this.at, {this.radius = 0.08, this.facingForward = false});
}

/// A cable from a pulley at [anchor] to [handle], with a small handle bar
/// across [handleWidth] (0 for a single grip).
class CableProp extends Prop {
  final PointOf anchor, handle;
  final double handleWidth;
  const CableProp(this.anchor, this.handle, {this.handleWidth = 0});
}

/// A short line from a point in a direction: rope ends, a handle, a strap.
class LineProp extends Prop {
  final PointOf from, to;
  const LineProp(this.from, this.to);
}

/// A rope attachment on a cable: the cable from [pulley] ends in a ring
/// [drop] short of the fists, and one strand runs from the ring through
/// each fist to a knob [tail] past it. The strands spread as the hands do.
class RopeProp extends Prop {
  final PointOf pulley;
  final double drop, tail;
  const RopeProp(this.pulley, {this.drop = 0.13, this.tail = 0.07});
}

/// A flexible line through [points], which may move with the loop (see
/// [PointsAt]): a jump rope, a battle rope.
class CurveProp extends Prop {
  final PointsAt points;
  const CurveProp(this.points);
}

/// A wheel (ab wheel, bike wheel) of [radius] at [at], spinning in the
/// side plane.
class WheelProp extends Prop {
  final PointOf at;
  final double radius;
  const WheelProp(this.at, {this.radius = 0.1});
}

// ─── Reaching ─────────────────────────────────────────────────────────────────

/// Puts a hand (or foot) on a point, bending the elbow (or knee) toward
/// [pole]: a direction in the limb's own terms, where +z points out to
/// that limb's side. Hands on a bar, feet on a platform.
class Reach {
  /// The point for each side; null leaves that limb as posed.
  final PointOf? Function(Side side) target;
  final Vec3 pole;
  const Reach(this.target, {this.pole = const Vec3(0, -1, 0)});
}

/// Two-bone IK: the middle joint and the (clamped) end point for a limb
/// from [root] with segment lengths [a] and [b] reaching for [target].
(Vec3, Vec3) solveTwoBone(
  Vec3 root,
  Vec3 target,
  double a,
  double b,
  Vec3 pole,
) {
  final toTarget = target - root;
  final dist = toTarget.length.clamp((a - b).abs() + 1e-4, a + b - 1e-4);
  final u = toTarget.length == 0 ? const Vec3(0, -1, 0) : toTarget.unit;
  var p = pole - u * pole.dot(u);
  if (p.length < 1e-6) {
    final alt = u.y.abs() < 0.9 ? const Vec3(0, -1, 0) : const Vec3(1, 0, 0);
    p = alt - u * alt.dot(u);
  }
  p = p.unit;
  final x = (a * a - b * b + dist * dist) / (2 * dist);
  final h = math.sqrt(math.max(0, a * a - x * x));
  final mid = root + u * x + p * h;
  return (mid, root + u * dist);
}

// ─── Motion ───────────────────────────────────────────────────────────────────

// ─── Balance ──────────────────────────────────────────────────────────────────

/// Keeps a standing lift balanced: the pelvis and everything above it slide
/// forward or back until [over] (the bar) — or the centre of mass when
/// [over] is null — sits above the middle of the feet, and the legs are
/// re-solved to the planted ankles. The figure only needs posing for its
/// torso and arm angles; the hips go back as far as the lift needs. Use it
/// with [MotionAnchor.feet].
class Balance {
  final PointOf? over;

  /// Where along the foot to balance, 0 at the heel and 1 at the toes.
  final double at;

  /// A hinge (RDL, good morning, bent row): the shins hold this forward
  /// tilt in degrees and the knees stay put, so the hips travel back and
  /// down along the thighs instead of the knees sliding forward. Null lets
  /// the knees go where the posed hip height puts them (squats).
  final double? shin;

  /// The load's mass as a share of the body's. When set, the body and the
  /// load at [over] balance together (a lifter leans back against a heavy
  /// bar); when null, [over] alone goes over the feet.
  final double? load;
  const Balance({this.over, this.at = 0.45, this.shin, this.load});

  /// The point that has to sit above the feet.
  Vec3 point(Skeleton s) {
    final o = over?.call(s);
    if (o == null) return centreOfMass(s);
    final w = load;
    if (w == null) return o;
    return (centreOfMass(s) + o * w) * (1 / (1 + w));
  }
}

/// Rough centre of mass of the body, from standard segment mass shares.
Vec3 centreOfMass(Skeleton s) {
  var sum = Vec3.zero;
  var mass = 0.0;
  void add(Vec3 a, Vec3 b, double m, [double at = 0.45]) {
    sum = sum + Vec3.lerp(a, b, at) * m;
    mass += m;
  }

  add(s.pelvis, s.neck, 0.50, 0.5);
  add(s.neck, s.head, 0.08, 0.7);
  for (final side in Side.values) {
    add(s.shoulder(side), s.elbow(side), 0.028);
    add(s.elbow(side), s.hand(side), 0.022);
    add(s.hip(side), s.knee(side), 0.10);
    add(s.knee(side), s.ankle(side), 0.046);
    add(s.ankle(side), s.toe(side), 0.015);
  }
  return sum * (1 / mass);
}

/// How the keyframes loop.
enum MotionLoop {
  /// A → B → A with a short hold at each end: a rep.
  rep,

  /// A → B → C → … → A at a steady pace: running, cycling, rowing.
  cycle,

  /// One pose with a slow breathing sway: holds and planks.
  hold,
}

/// One exercise's figure.
class ExerciseMotion {
  /// Keyframes. A [MotionLoop.rep] moves from the first to the last and
  /// back; a [MotionLoop.cycle] steps through them all and wraps.
  final List<Pose> poses;
  final MotionLoop loop;
  final MotionAnchor anchor;

  /// Where the [anchor] sits in the world. Props are placed relative to it.
  final Vec3 anchorAt;

  final List<Prop> props;

  /// Target body parts, drawn in the accent.
  final Set<BodyPart> target;

  /// Camera angle about the vertical axis, degrees. 0 looks at the figure's
  /// right side (it faces right on screen); 90 looks at its back; -90 at
  /// its front.
  final double view;

  /// Camera tilt, degrees: positive looks down from above.
  final double tilt;

  /// One loop, in milliseconds.
  final int periodMs;

  /// Optional reach targets that override the posed angles of the hands
  /// and feet.
  final Reach? hands, feet;

  /// Keeps a standing lift over its feet (see [Balance]).
  final Balance? balance;

  /// The catalog's primary and secondary muscles ("Hamstrings", "Glutes"),
  /// for drawing them on the body.
  final Set<String> primary, secondary;

  const ExerciseMotion({
    required this.poses,
    this.loop = MotionLoop.rep,
    this.anchor = MotionAnchor.feet,
    this.anchorAt = Vec3.zero,
    this.props = const [],
    this.target = const {},
    this.view = 20,
    this.tilt = 8,
    this.periodMs = 2600,
    this.hands,
    this.feet,
    this.balance,
    this.primary = const {},
    this.secondary = const {},
  });

  ExerciseMotion copyWith({
    List<Pose>? poses,
    MotionLoop? loop,
    MotionAnchor? anchor,
    Vec3? anchorAt,
    List<Prop>? props,
    Set<BodyPart>? target,
    double? view,
    double? tilt,
    int? periodMs,
    Reach? hands,
    Reach? feet,
    Balance? balance,
    Set<String>? primary,
    Set<String>? secondary,
  }) => ExerciseMotion(
    poses: poses ?? this.poses,
    loop: loop ?? this.loop,
    anchor: anchor ?? this.anchor,
    anchorAt: anchorAt ?? this.anchorAt,
    props: props ?? this.props,
    target: target ?? this.target,
    view: view ?? this.view,
    tilt: tilt ?? this.tilt,
    periodMs: periodMs ?? this.periodMs,
    hands: hands ?? this.hands,
    feet: feet ?? this.feet,
    balance: balance ?? this.balance,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
  );

  /// The pose at loop phase [t] (0–1).
  Pose poseAt(double t) {
    t = t - t.floorToDouble();
    switch (loop) {
      case MotionLoop.hold:
        final sway = (1 - math.cos(2 * math.pi * t)) / 2;
        return poses.length > 1
            ? Pose.lerp(poses[0], poses[1], sway)
            : poses[0];
      case MotionLoop.rep:
        if (poses.length < 2) return poses[0];
        // Through every keyframe and back: start, …, end, …, start.
        final u = repCurve(t) * (poses.length - 1);
        final i = math.min(u.floor(), poses.length - 2);
        return Pose.lerp(poses[i], poses[i + 1], u - i);
      case MotionLoop.cycle:
        final n = poses.length;
        final x = t * n;
        final i = x.floor() % n;
        final k = x - x.floorToDouble();
        final eased = (1 - math.cos(math.pi * k)) / 2;
        return Pose.lerp(poses[i], poses[(i + 1) % n], eased);
    }
  }

  /// Rep timing: hold at the start, move, hold at the end, return.
  static double repCurve(double t) {
    double ease(double x) => (1 - math.cos(math.pi * x)) / 2;
    if (t < 0.12) return 0;
    if (t < 0.47) return ease((t - 0.12) / 0.35);
    if (t < 0.62) return 1;
    if (t < 0.97) return 1 - ease((t - 0.62) / 0.35);
    return 0;
  }

  /// The phase that shows the move best in a still: the end of the rep.
  double get stillPhase => switch (loop) {
    MotionLoop.rep => 0.55,
    MotionLoop.cycle => 0.12,
    MotionLoop.hold => 0,
  };

  /// The skeleton at phase [t], moved so the anchor sits at [anchorAt].
  Skeleton skeletonAt(double t) {
    final solved = Skeleton.solve(poseAt(t));
    final d = anchorAt - anchor.of(solved);
    var s = solved.map((v) => v + d);
    Vec3 sided(Vec3 v, Side side) => Vec3(v.x, v.y, v.z * side.sign);
    if (balance case final b?) s = _balanced(s, b);
    if (hands case final r?) {
      for (final side in Side.values) {
        final target = r.target(side);
        if (target == null) continue;
        final (mid, end) = solveTwoBone(
          s.shoulder(side),
          target(s),
          Body.upperArm,
          Body.forearm,
          sided(r.pole, side),
        );
        s = s.withLimb(side, arm: true, mid: mid, end: end);
      }
    }
    if (feet case final r?) {
      for (final side in Side.values) {
        final target = r.target(side);
        if (target == null) continue;
        final (mid, end) = solveTwoBone(
          s.hip(side),
          target(s),
          Body.thigh,
          Body.shin,
          sided(r.pole, side),
        );
        s = s.withLimb(side, arm: false, mid: mid, end: end);
      }
    }
    return s;
  }

  /// [s] with the upper body slid over the feet and the legs re-solved to
  /// the planted ankles (see [Balance]).
  static Skeleton _balanced(Skeleton s, Balance b) {
    double midfoot(Skeleton s) {
      var x = 0.0;
      for (final side in Side.values) {
        x += s.heel(side).x + (s.toe(side).x - s.heel(side).x) * b.at;
      }
      return x / 2;
    }

    final target = midfoot(s);
    if (b.shin case final tilt?) return _hinged(s, b, target, tilt);
    final reach = (Body.thigh + Body.shin) * 0.985;
    for (var i = 0; i < 4; i++) {
      final x = b.point(s).x;
      var shift = Vec3(target - x, 0, 0);
      // Drop the hips when the legs could not reach the ankles from there.
      var drop = 0.0;
      for (final side in Side.values) {
        final hip = s.hip(side) + shift, ankle = s.ankle(side);
        final dx = hip.x - ankle.x, dz = hip.z - ankle.z;
        final maxDy = math.sqrt(math.max(0, reach * reach - dx * dx - dz * dz));
        final dy = hip.y - ankle.y;
        if (dy > maxDy) drop = math.max(drop, dy - maxDy);
      }
      shift = shift + Vec3(0, -drop, 0);
      s = s.shiftUpper(shift);
      for (final side in Side.values) {
        final (knee, ankle) = solveTwoBone(
          s.hip(side),
          s.ankle(side),
          Body.thigh,
          Body.shin,
          Vec3(1, 0, 0.12 * side.sign),
        );
        s = s.withLimb(side, arm: false, mid: knee, end: ankle);
      }
    }
    return s;
  }

  /// The hinge form of [_balanced]: knees fixed at [tilt] degrees of shin
  /// lean over the planted ankles, hips on the thigh's arc behind them.
  static Skeleton _hinged(Skeleton s, Balance b, double target, double tilt) {
    // Knee to ankle points down and a little back.
    final shinDir = segmentDirection(90 + tilt, 0, 0);
    final knees = {
      for (final side in Side.values)
        side: s.ankle(side) - shinDir * Body.shin + Vec3(0, 0, 0),
    };
    for (var i = 0; i < 5; i++) {
      final x = b.point(s).x;
      s = s.shiftUpper(Vec3(target - x, 0, 0));
      // Put the hips back on the thigh's reach from the knees.
      var dy = 0.0;
      for (final side in Side.values) {
        final hip = s.hip(side), knee = knees[side]!;
        final dx = hip.x - knee.x, dz = hip.z - knee.z;
        final h = math.sqrt(
          math.max(0, Body.thigh * Body.thigh - dx * dx - dz * dz),
        );
        dy += (knee.y + h - hip.y) / 2;
      }
      s = s.shiftUpper(Vec3(0, dy, 0));
    }
    for (final side in Side.values) {
      // Re-aim the thigh exactly at the knee from where the hip ended up.
      final hip = s.hip(side);
      final knee = hip + (knees[side]! - hip).unit * Body.thigh;
      final ankle = knee + shinDir * Body.shin;
      s = s.withLimb(side, arm: false, mid: knee, end: ankle);
    }
    return s;
  }
}
