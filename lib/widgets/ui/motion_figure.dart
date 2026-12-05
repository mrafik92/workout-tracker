import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/exercise_motion.dart';
import '../../theme/app_theme.dart';

/// An exercise shown as a moving stick figure (spec
/// docs/specs/2026-12-04-exercise-motion.md). It sits on a `surfaceHigh`
/// inset, loops [motion] while [animate] is true, and holds the end of the
/// rep as a still otherwise (and whenever the system asks for reduced
/// motion). With [plays] set it performs that many reps and then holds the
/// still. Near-side limbs are `text`, the far side recedes, the target
/// limbs are `accent`, and equipment is drawn quietly in between.
class MotionFigure extends StatefulWidget {
  const MotionFigure({
    super.key,
    required this.motion,
    this.animate = true,
    this.size,
    this.radius = AppRadius.control,
    this.semanticLabel,
    this.style = FigureStyle.mannequin,
    this.plays,
  });

  final ExerciseMotion motion;

  /// Solid mannequin (the default) or the original stick figure.
  final FigureStyle style;
  final bool animate;

  /// How many reps to perform before holding the still (Ready's rows play
  /// one as they land). Null loops for as long as [animate] is true.
  final int? plays;

  /// Square side. Null fills the parent's width as a square.
  final double? size;

  final double radius;
  final String? semanticLabel;

  @override
  State<MotionFigure> createState() => _MotionFigureState();
}

class _MotionFigureState extends State<MotionFigure>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this);
  late MotionLayout _layout = MotionLayout.of(
    widget.motion,
    style: widget.style,
  );

  @override
  void didUpdateWidget(MotionFigure old) {
    super.didUpdateWidget(old);
    if (!identical(old.motion, widget.motion) || old.style != widget.style) {
      _layout = MotionLayout.of(widget.motion, style: widget.style);
    }
    if (old.plays != widget.plays || !identical(old.motion, widget.motion)) {
      // A new count (or a new exercise) plays afresh.
      _clock.stop();
      _played = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  /// Whether the [MotionFigure.plays] reps have been started.
  bool _played = false;

  void _sync() {
    final run = widget.animate && !AppMotion.reduced(context);
    _clock.duration = Duration(milliseconds: widget.motion.periodMs);
    if (!run) {
      if (_clock.isAnimating) _clock.stop();
      return;
    }
    if (_clock.isAnimating) return;
    final plays = widget.plays;
    if (plays == null) {
      _clock.repeat();
    } else if (!_played && plays > 0) {
      _played = true;
      // Ends with the clock stopped, so the painter shows the still.
      _clock.repeat(count: plays);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final c = context.colors;
    final figure = DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceHigh,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: MotionPainter(
            motion: widget.motion,
            layout: _layout,
            colors: MotionColors.of(c),
            phase: _clock,
            stillPhase: widget.motion.stillPhase,
            animating: () => _clock.isAnimating,
            style: widget.style,
          ),
        ),
      ),
    );
    return Semantics(
      image: true,
      label: widget.semanticLabel,
      child: widget.size == null
          ? AspectRatio(aspectRatio: 1, child: figure)
          : SizedBox.square(dimension: widget.size, child: figure),
    );
  }
}

/// The colours a [MotionPainter] uses, all derived from [AppColors].
class MotionColors {
  final Color body, far, target, targetFar, prop, propFill, backdrop;
  final Color floor, skirting, seam, shadow, wallSeam;
  const MotionColors({
    required this.wallSeam,
    required this.floor,
    required this.skirting,
    required this.seam,
    required this.shadow,
    required this.body,
    required this.far,
    required this.target,
    required this.targetFar,
    required this.prop,
    required this.propFill,
    required this.backdrop,
  });

  factory MotionColors.of(AppColors c) => MotionColors(
    body: c.text,
    far: c.figureFar,
    target: c.accent,
    targetFar: c.accentDim,
    prop: c.figureProp,
    propFill: c.figurePropFill,
    backdrop: c.surfaceHigh,
    floor: c.figureFloor,
    skirting: c.figureSkirting,
    seam: c.figureSeam,
    shadow: c.figureShadow,
    wallSeam: c.figureWallSeam,
  );
}

// ─── Camera ───────────────────────────────────────────────────────────────────

/// A world point seen by the camera: [x] right, [y] down, [depth] toward
/// the viewer.
class _P {
  final double x, y, depth;
  const _P(this.x, this.y, this.depth);
  Offset get o => Offset(x, y);
}

class _Camera {
  final double cy, sy, ct, st;
  _Camera(double view, double tilt)
    : cy = math.cos(view * math.pi / 180),
      sy = math.sin(view * math.pi / 180),
      ct = math.cos(tilt * math.pi / 180),
      st = math.sin(tilt * math.pi / 180);

  /// The depth of [p] before the tilt: how far it sits toward the camera
  /// along the floor.
  double unTilt(_P p) => p.depth * ct + p.y * st;

  /// The world direction that runs left to right on screen.
  Vec3 get lateral => Vec3(cy, 0, sy);

  /// The world direction that points at the viewer (a unit vector).
  Vec3 get toward => Vec3(-sy * ct, st, cy * ct);

  _P project(Vec3 v) {
    final x = v.x * cy + v.z * sy;
    final d = v.z * cy - v.x * sy;
    final up = v.y * ct - d * st;
    final depth = d * ct + v.y * st;
    return _P(x, -up, depth);
  }
}

/// The fixed framing of one motion: the bounds of every frame, in camera
/// units, so the figure never shifts or rescales during the loop.
class MotionLayout {
  final Rect bounds;

  /// Nearest and farthest depth (before the camera tilt) any part reaches
  /// in the loop: the wall stands behind [back], the floor seams stop in
  /// front of [front].
  final double back, front;
  const MotionLayout(this.bounds, {this.back = 0, this.front = 0});

  static final _cache = {
    for (final s in FigureStyle.values) s: Expando<MotionLayout>(),
  };

  factory MotionLayout.of(
    ExerciseMotion m, {
    FigureStyle style = FigureStyle.stick,
  }) => _cache[style]![m] ??= _measure(m, style);

  static MotionLayout _measure(ExerciseMotion m, FigureStyle style) {
    final cam = _Camera(m.view, m.tilt);
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    var back = double.infinity, front = -double.infinity;
    void add(_P p, [double pad = 0]) {
      final d = cam.unTilt(p);
      back = math.min(back, d);
      front = math.max(front, d);
      minX = math.min(minX, p.x - pad);
      maxX = math.max(maxX, p.x + pad);
      minY = math.min(minY, p.y - pad);
      maxY = math.max(maxY, p.y + pad);
    }

    const samples = 24;
    for (var i = 0; i < samples; i++) {
      final scene = _Scene.build(m, cam, i / samples, style);
      for (final e in scene.items) {
        if (!e.measure) continue;
        for (final p in e.points) {
          add(p, e.pad);
        }
      }
    }
    return MotionLayout(
      Rect.fromLTRB(minX, minY, maxX, maxY),
      back: back,
      front: front,
    );
  }
}

// ─── Painter ──────────────────────────────────────────────────────────────────

/// How the body is drawn: sticks, or a solid mannequin with the worked
/// muscles marked on it.
enum FigureStyle { stick, mannequin }

class MotionPainter extends CustomPainter {
  MotionPainter({
    required this.motion,
    required this.layout,
    required this.colors,
    required this.phase,
    required this.stillPhase,
    required this.animating,
    this.style = FigureStyle.stick,
  }) : super(repaint: phase);

  final FigureStyle style;

  final ExerciseMotion motion;
  final MotionLayout layout;
  final MotionColors colors;
  final Animation<double> phase;
  final double stillPhase;
  final bool Function() animating;

  /// Share of the square kept clear around the figure.
  static const _margin = 0.1;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animating() ? phase.value : stillPhase;
    paintAt(canvas, size, t);
  }

  /// Paints the figure at loop phase [t]. Also used by the preview tooling.
  void paintAt(Canvas canvas, Size size, double t) {
    final b = layout.bounds;
    final inner = size.shortestSide * (1 - 2 * _margin);
    final scale = inner / math.max(b.width, b.height);
    final dx = (size.width - b.width * scale) / 2 - b.left * scale;
    final dy = (size.height - b.height * scale) / 2 - b.top * scale;
    Offset px(_P p) => Offset(p.x * scale + dx, p.y * scale + dy);

    final cam = _Camera(motion.view, motion.tilt);
    final scene = _Scene.build(motion, cam, t, style);
    // The room only where there is space for it, not in list thumbnails.
    if (style == FigureStyle.mannequin && size.shortestSide >= 96) {
      _paintRoom(canvas, size, cam, scale, dx, dy, t);
    }

    // Limb width in pixels, with a floor so thumbnails stay legible.
    final limb = math.max(0.052 * scale, 2.2);
    final thin = math.max(limb * 0.32, 1.2);

    final items = style == FigureStyle.mannequin
        ? _Scene.ordered(scene.items, cam.toward)
        : _Scene.byDepth(scene.items);

    final halo = Paint()
      ..color = colors.backdrop
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..style = PaintingStyle.fill;

    for (final e in items) {
      final color = switch (e.role) {
        _Role.body => colors.body,
        _Role.far => colors.far,
        _Role.target => colors.target,
        _Role.targetFar => colors.targetFar,
        _Role.prop => colors.prop,
        _Role.propFill => colors.propFill,
      };
      final w = switch (e.weight) {
        _Weight.limb => limb,
        _Weight.torso => limb * 1.25,
        _Weight.thin => thin,
        _Weight.bar => math.max(limb * 0.45, 1.6),
        _Weight.skin => 0.0,
      };
      final pts = [for (final p in e.points) px(p)];
      final clip = e.clip;
      if (clip != null) {
        canvas
          ..save()
          ..clipPath(Path()..addPolygon([for (final p in clip) px(p)], true));
      }
      switch (e.shape) {
        case _Shape.line:
          if (e.halo) {
            halo.strokeWidth = w + limb * 0.7;
            canvas.drawLine(pts[0], pts[1], halo);
          }
          stroke
            ..color = color
            ..strokeWidth = w;
          canvas.drawLine(pts[0], pts[1], stroke);
        case _Shape.polygon:
          final path = Path()..addPolygon(pts, true);
          if (e.halo) {
            halo.strokeWidth = w + limb * 0.7;
            canvas.drawPath(path, halo);
          }
          if (e.fill) {
            fill.color = color;
            canvas.drawPath(path, fill);
          }
          if (e.outline) {
            stroke
              ..color = color
              ..strokeWidth = w;
            canvas.drawPath(path, stroke);
          }
        case _Shape.circle:
          final r = e.radius * scale;
          if (e.halo) {
            canvas.drawCircle(
              pts[0],
              r + limb * 0.35,
              Paint()..color = colors.backdrop,
            );
          }
          fill.color = color;
          canvas.drawCircle(pts[0], r, fill);
        case _Shape.floor:
          stroke
            ..color = color
            ..strokeWidth = thin;
          final y = pts[0].dy;
          canvas.drawLine(
            Offset(size.width * _margin * 0.6, y),
            Offset(size.width * (1 - _margin * 0.6), y),
            stroke,
          );
        case _Shape.polyline:
          final path = Path()..addPolygon(pts, false);
          if (e.halo) {
            halo.strokeWidth = w + limb * 0.7;
            canvas.drawPath(path, halo);
          }
          stroke
            ..color = color
            ..strokeWidth = w;
          canvas.drawPath(path, stroke);
      }
      if (clip != null) canvas.restore();
    }
  }

  /// The wall, the floor with a few seams, the skirting, and a flat
  /// contact shadow under the body. Only for figures with a floor.
  void _paintRoom(
    Canvas canvas,
    Size size,
    _Camera cam,
    double scale,
    double dx,
    double dy,
    double t,
  ) {
    final floorY = motion.props.whereType<FloorProp>().firstOrNull?.y;
    if (floorY == null) return;
    // Screen y (pixels) of a floor point at pre-tilt depth d.
    double floorAt(double d) => -(floorY * cam.ct - d * cam.st) * scale + dy;
    // The wall stands well back so the floor reads as a floor.
    final wallD = layout.back - 1.4;
    final base = floorAt(wallD);
    final paint = Paint();
    // Wall panel joints every 1.2 m.
    final joint = Paint()
      ..color = colors.wallSeam
      ..strokeWidth = math.max(scale * 0.008, 1);
    final step = 1.2 * scale;
    for (var x = dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, base), joint);
    }
    canvas.drawRect(
      Rect.fromLTRB(0, base, size.width, size.height),
      paint..color = colors.floor,
    );
    // Skirting: a strip at the foot of the wall.
    final skirt = 0.09 * scale * cam.ct;
    canvas.drawRect(
      Rect.fromLTRB(0, base - skirt, size.width, base),
      paint..color = colors.skirting,
    );
    // Floor seams every 0.6 m, back to front, stopping past the figure.
    final seam = Paint()
      ..color = colors.seam
      ..strokeWidth = math.max(scale * 0.006, 0.8);
    for (var d = wallD + 0.6; d < layout.front + 0.6; d += 0.6) {
      final y = floorAt(d);
      if (y > size.height) break;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), seam);
    }
    // Contact shadow: under the parts of the body near the floor.
    final s = motion.skeletonAt(t);
    final low = <Vec3>[
      for (final v in [
        s.lToe,
        s.rToe,
        s.heel(Side.left),
        s.heel(Side.right),
        s.lKnee,
        s.rKnee,
        s.pelvis,
        s.lHand,
        s.rHand,
      ])
        if (v.y < floorY + 0.35) v,
    ];
    if (low.isEmpty) return;
    var minX = double.infinity, maxX = -double.infinity;
    var minD = double.infinity, maxD = -double.infinity;
    for (final v in low) {
      final q = cam.project(Vec3(v.x, floorY, v.z));
      final d = cam.unTilt(q);
      minX = math.min(minX, q.x);
      maxX = math.max(maxX, q.x);
      minD = math.min(minD, d);
      maxD = math.max(maxD, d);
    }
    final cx = (minX + maxX) / 2 * scale + dx;
    final cd = (minD + maxD) / 2;
    final rx = ((maxX - minX) / 2 + 0.1) * scale;
    final ry = math.max(((maxD - minD) / 2 + 0.12) * cam.st * scale, 1.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, floorAt(cd)),
        width: rx * 2,
        height: ry * 2,
      ),
      paint..color = colors.shadow,
    );
  }

  @override
  bool shouldRepaint(MotionPainter old) =>
      old.motion != motion ||
      old.colors.body != colors.body ||
      old.colors.backdrop != colors.backdrop ||
      old.stillPhase != stillPhase ||
      old.style != style;
}

// ─── Scene ────────────────────────────────────────────────────────────────────

enum _Role { body, far, target, targetFar, prop, propFill }

enum _Weight { limb, torso, thin, bar, skin }

enum _Shape { line, polygon, circle, floor, polyline }

/// One drawable: a few projected points, a colour role and a sort depth.
class _Item {
  final _Shape shape;
  final List<_P> points;
  final _Role role;
  final _Weight weight;
  final double depth;

  /// 0: background equipment (floor, benches, cables), drawn first.
  /// 1: the body and what it holds, sorted by depth.
  final int layer;
  final bool halo;
  final bool outline;

  /// Polygons only: false draws just the outline (a wheel, a ring).
  final bool fill;
  final double radius;

  /// Extra room this item needs around its points, for the framing.
  final double pad;

  /// Drawn only inside this outline (a muscle on its limb).
  final List<_P>? clip;

  /// False leaves the item out of the framing: machine columns and cables
  /// may run off the edge so the body stays large.
  final bool measure;

  /// The body part this item belongs to (its outline and its muscles),
  /// for the mannequin's front-to-back order. Props have none.
  final _Group? group;

  /// Props only: the world points behind [points] (a disc's centre), so
  /// the draw order can tell which hand holds it.
  final List<Vec3>? world;

  _Item(
    this.shape,
    this.points, {
    required this.role,
    this.weight = _Weight.limb,
    double? depth,
    this.layer = 1,
    this.halo = false,
    this.outline = false,
    this.fill = true,
    this.radius = 0,
    this.pad = 0.03,
    this.clip,
    this.measure = true,
    this.group,
    this.world,
  }) : depth =
           depth ??
           points.fold<double>(0, (s, p) => s + p.depth) / points.length;
}

class _Scene {
  final List<_Item> items;
  _Scene(this.items);

  /// The stick figure's order: background first, then everything by the
  /// depth of its middle.
  static List<_Item> byDepth(List<_Item> items) {
    final index = {for (var i = 0; i < items.length; i++) items[i]: i};
    return [...items]..sort((a, b) {
      final layer = a.layer.compareTo(b.layer);
      if (layer != 0) return layer;
      final depth = a.depth.compareTo(b.depth);
      return depth != 0 ? depth : index[a]!.compareTo(index[b]!);
    });
  }

  /// The mannequin's order. Comparing the middles of two parts goes wrong
  /// as they move (a near arm raised forward has its middle behind the
  /// chest's and would vanish behind it), so instead each pair that
  /// overlaps on screen is compared where it overlaps, joined parts keep a
  /// fixed order, and the parts are then put in an order that honours all
  /// of that. Parts that don't overlap may swap freely, which nobody sees.
  static List<_Item> ordered(List<_Item> items, Vec3 toward) {
    final back = byDepth([
      for (final e in items)
        if (e.layer == 0) e,
    ]);
    final groups = <_Group, List<_Item>>{};
    var props = 0;
    for (final e in items) {
      if (e.layer == 0) continue;
      final g = e.group ?? _Group.prop(e, props++);
      groups.putIfAbsent(g, () => []).add(e);
    }
    final gs = groups.keys.toList();
    for (final g in gs) {
      g.mid = groups[g]!.first.depth;
    }
    _Group.markHeld(gs);

    // Every "lo under hi", surest first.
    final n = gs.length;
    final wants = <(int, int, double)>[];
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final over = _Group.over(gs[i], gs[j], toward);
        if (over == null) continue;
        final (aOver, sure) = over;
        wants.add(aOver ? (j, i, sure) : (i, j, sure));
      }
    }
    wants.sort((x, y) => y.$3.compareTo(x.$3));

    // Keep each one unless it contradicts surer ones already kept (the
    // rough shapes can disagree around a loop of three parts).
    final after = List.generate(n, (_) => <int>[]);
    final pending = List.filled(n, 0);
    bool reaches(int from, int to) {
      final seen = List.filled(n, false);
      final stack = [from];
      while (stack.isNotEmpty) {
        final k = stack.removeLast();
        if (k == to) return true;
        if (seen[k]) continue;
        seen[k] = true;
        stack.addAll(after[k]);
      }
      return false;
    }

    for (final (lo, hi, _) in wants) {
      if (reaches(hi, lo)) continue;
      after[lo].add(hi);
      pending[hi]++;
    }

    final out = [...back];
    final done = List.filled(n, false);
    for (var k = 0; k < n; k++) {
      // The farthest group with nothing left that must go under it.
      var pick = -1;
      for (var i = 0; i < n; i++) {
        if (done[i] || pending[i] > 0) continue;
        if (pick < 0 || gs[i].mid < gs[pick].mid) pick = i;
      }
      done[pick] = true;
      for (final h in after[pick]) {
        pending[h]--;
      }
      out.addAll(groups[gs[pick]]!);
    }
    return out;
  }

  factory _Scene.build(
    ExerciseMotion m,
    _Camera cam,
    double t,
    FigureStyle style,
  ) {
    final s = m.skeletonAt(t);
    final items = <_Item>[];
    _P p(Vec3 v) => cam.project(v);
    if (style == FigureStyle.mannequin) {
      _Mannequin(m, s, cam, items).build();
      for (final prop in m.props) {
        // The room painter draws the floor itself.
        if (prop is FloorProp) continue;
        _addProp(items, prop, s, cam, t, columns: true);
      }
      return _Scene(items);
    }

    // Which side is nearer the camera, for the arms and the legs.
    final (rightArmNear, rightLegNear) = _nearSides(m, cam);

    _Role role(BodyPart part, bool near) {
      final hit = m.target.contains(part);
      if (hit) return near ? _Role.target : _Role.targetFar;
      return near ? _Role.body : _Role.far;
    }

    void limb(Vec3 a, Vec3 b, BodyPart part, bool near) {
      items.add(
        _Item(_Shape.line, [p(a), p(b)], role: role(part, near), halo: true),
      );
    }

    for (final side in Side.values) {
      final armNear = (side == Side.right) == rightArmNear;
      final legNear = (side == Side.right) == rightLegNear;
      limb(s.shoulder(side), s.elbow(side), BodyPart.upperArms, armNear);
      limb(s.elbow(side), s.hand(side), BodyPart.forearms, armNear);
      limb(s.hip(side), s.knee(side), BodyPart.thighs, legNear);
      limb(s.knee(side), s.ankle(side), BodyPart.shins, legNear);
      items.add(
        _Item(
          _Shape.line,
          [p(s.heel(side)), p(s.toe(side))],
          role: legNear ? _Role.body : _Role.far,
          weight: _Weight.bar,
          halo: true,
        ),
      );
    }

    // Torso: a flat quad from the shoulders to the hips, pushed a touch
    // back so limbs at the same depth draw over it.
    final torso = [p(s.lShoulder), p(s.rShoulder), p(s.rHip), p(s.lHip)];
    final torsoDepth = torso.fold<double>(0, (a, q) => a + q.depth) / 4 - 0.03;
    final torsoRole = m.target.contains(BodyPart.torso)
        ? _Role.target
        : _Role.body;
    items
      ..add(
        _Item(
          _Shape.polygon,
          torso,
          role: torsoRole,
          weight: _Weight.torso,
          depth: torsoDepth,
          halo: true,
          outline: true,
        ),
      )
      ..add(
        _Item(
          _Shape.line,
          [p(s.neck), p(s.head)],
          role: m.target.contains(BodyPart.neck) ? _Role.target : _Role.body,
          depth: torsoDepth + 0.01,
        ),
      )
      ..add(
        _Item(
          _Shape.circle,
          [p(s.head)],
          role: _Role.body,
          radius: Body.headRadius,
          halo: true,
          depth: torsoDepth + 0.02,
          pad: Body.headRadius + 0.02,
        ),
      );

    for (final prop in m.props) {
      _addProp(items, prop, s, cam, t);
    }
    return _Scene(items);
  }

  static void _addProp(
    List<_Item> items,
    Prop prop,
    Skeleton s,
    _Camera cam,
    double t, {
    bool columns = false,
  }) {
    _P p(Vec3 v) => cam.project(v);

    /// A cable machine's column behind a pulley at [a], from the floor up
    /// past the top of the frame. Left out of the framing.
    void column(Vec3 a) {
      if (!columns) return;
      final side = cam.lateral * 0.045;
      final back = Vec3(cam.sy, 0, -cam.cy) * 0.06;
      final foot = Vec3(a.x, 0, a.z) + back, top = Vec3(a.x, 2.6, a.z) + back;
      items.add(
        _Item(
          _Shape.polygon,
          [p(foot - side), p(foot + side), p(top + side), p(top - side)],
          role: _Role.propFill,
          weight: _Weight.thin,
          layer: 0,
          depth: -1e8,
          measure: false,
          pad: 0,
        ),
      );
    }

    List<_P> disc(Vec3 c, Vec3 normal, double r) {
      final n = normal.unit;
      final helper = n.y.abs() < 0.9
          ? const Vec3(0, 1, 0)
          : const Vec3(1, 0, 0);
      final u = n.cross(helper).unit;
      final v = n.cross(u).unit;
      return [
        for (var i = 0; i < 18; i++)
          p(
            c +
                u * (r * math.cos(i * math.pi / 9)) +
                v * (r * math.sin(i * math.pi / 9)),
          ),
      ];
    }

    switch (prop) {
      case FloorProp(:final y):
        items.add(
          _Item(
            _Shape.floor,
            [p(Vec3(s.ankles.x, y, s.ankles.z))],
            role: _Role.prop,
            layer: 0,
            depth: -1e9,
            pad: 0,
          ),
        );
      case BoxProp(:final center, :final half, :final pitch, :final frame):
        final corners = <Vec3>[
          for (final sx in [-1.0, 1.0])
            for (final sy in [-1.0, 1.0])
              for (final sz in [-1.0, 1.0])
                rotateAbout(
                      Vec3(half.x * sx, half.y * sy, half.z * sz),
                      const Vec3(0, 0, 1),
                      pitch,
                    ) +
                    center,
        ].map(p).toList();
        items.add(
          _Item(
            _Shape.polygon,
            _hull(corners),
            role: frame ? _Role.prop : _Role.propFill,
            weight: _Weight.thin,
            layer: 0,
            outline: true,
          ),
        );
      case BeamProp(:final from, :final to):
        items.add(
          _Item(
            _Shape.line,
            [p(from(s)), p(to(s))],
            role: _Role.prop,
            weight: _Weight.bar,
            layer: 0,
          ),
        );
      case BarbellProp(
        :final at,
        :final halfLength,
        :final plates,
        :final plateRadius,
      ):
        final c = at(s);
        const axis = Vec3(0, 0, 1);
        final a = c - axis * halfLength, b = c + axis * halfLength;
        items.add(
          _Item(
            _Shape.line,
            [p(a), p(b)],
            role: _Role.prop,
            weight: _Weight.bar,
            world: [a, b],
          ),
        );
        if (plates) {
          for (final end in [-1.0, 1.0]) {
            final pc = c + axis * (halfLength * 0.78 * end);
            items.add(
              _Item(
                _Shape.polygon,
                disc(pc, axis, plateRadius),
                role: _Role.prop,
                weight: _Weight.thin,
                outline: true,
                halo: true,
                world: [pc],
              ),
            );
          }
        }
      case DumbbellProp(:final at, :final neutral, :final size):
        final c = at(s);
        final axis = neutral ? const Vec3(1, 0, 0) : const Vec3(0, 0, 1);
        final h = 0.075 * size;
        items.add(
          _Item(
            _Shape.line,
            [p(c - axis * h), p(c + axis * h)],
            role: _Role.prop,
            weight: _Weight.bar,
            world: [c - axis * h, c + axis * h],
          ),
        );
        for (final end in [-1.0, 1.0]) {
          items.add(
            _Item(
              _Shape.polygon,
              disc(c + axis * (h * end), axis, 0.045 * size),
              role: _Role.prop,
              weight: _Weight.thin,
              outline: true,
              halo: true,
              world: [c + axis * (h * end)],
            ),
          );
        }
      case DiscProp(:final at, :final radius, :final facingForward):
        items.add(
          _Item(
            _Shape.polygon,
            disc(
              at(s),
              facingForward ? const Vec3(1, 0, 0) : const Vec3(0, 0, 1),
              radius,
            ),
            role: _Role.prop,
            weight: _Weight.thin,
            outline: true,
            halo: true,
            world: [at(s)],
          ),
        );
      case CableProp(:final anchor, :final handle, :final handleWidth):
        final a = anchor(s), h = handle(s);
        column(a);
        items
          ..add(
            _Item(
              _Shape.line,
              [p(a), p(h)],
              role: _Role.prop,
              weight: _Weight.thin,
              layer: 0,
              measure: !columns,
            ),
          )
          ..add(
            _Item(
              _Shape.polygon,
              disc(a, const Vec3(0, 0, 1), 0.035),
              role: _Role.prop,
              weight: _Weight.thin,
              layer: 0,
              outline: true,
              measure: !columns,
            ),
          );
        if (handleWidth > 0) {
          const axis = Vec3(0, 0, 1);
          items.add(
            _Item(
              _Shape.line,
              [p(h - axis * handleWidth), p(h + axis * handleWidth)],
              role: _Role.prop,
              weight: _Weight.bar,
              world: [h - axis * handleWidth, h + axis * handleWidth],
            ),
          );
        }
      case LineProp(:final from, :final to):
        final a = from(s), b = to(s);
        items.add(
          _Item(
            _Shape.line,
            [p(a), p(b)],
            role: _Role.prop,
            weight: _Weight.bar,
            world: [a, b],
          ),
        );
      case RopeProp(:final pulley, :final drop, :final tail):
        final a = pulley(s);
        final fists = s.hands;
        final ring = fists + (a - fists).unit * drop;
        column(a);
        items
          ..add(
            _Item(
              _Shape.line,
              [p(a), p(ring)],
              role: _Role.prop,
              weight: _Weight.thin,
              layer: 0,
              measure: !columns,
            ),
          )
          ..add(
            _Item(
              _Shape.polygon,
              disc(a, const Vec3(0, 0, 1), 0.035),
              role: _Role.prop,
              weight: _Weight.thin,
              layer: 0,
              outline: true,
              measure: !columns,
            ),
          );
        for (final side in Side.values) {
          final fist = s.hand(side);
          final knob = fist + (fist - ring).unit * tail;
          items
            ..add(
              _Item(
                _Shape.polyline,
                [p(ring), p(fist), p(knob)],
                role: _Role.prop,
                weight: _Weight.bar,
                world: [ring, fist, knob],
              ),
            )
            ..add(
              _Item(
                _Shape.circle,
                [p(knob)],
                role: _Role.prop,
                radius: 0.022,
                world: [knob],
              ),
            );
        }
      case CurveProp(:final points):
        final curve = points(s, t);
        items.add(
          _Item(
            _Shape.polyline,
            [for (final v in curve) p(v)],
            role: _Role.prop,
            weight: _Weight.bar,
            world: curve,
          ),
        );
      case WheelProp(:final at, :final radius):
        items.add(
          _Item(
            _Shape.polygon,
            disc(at(s), const Vec3(0, 0, 1), radius),
            role: _Role.prop,
            weight: _Weight.bar,
            outline: true,
            fill: false,
            world: [at(s)],
          ),
        );
    }
  }

  /// Convex hull of projected points (monotone chain), for box props.
  static List<_P> _hull(List<_P> pts) {
    final sorted = [...pts]
      ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
    double cross(_P o, _P a, _P b) =>
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    final lower = <_P>[], upper = <_P>[];
    for (final q in sorted) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, q) <= 0) {
        lower.removeLast();
      }
      lower.add(q);
    }
    for (final q in sorted.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, q) <= 0) {
        upper.removeLast();
      }
      upper.add(q);
    }
    return [...lower..removeLast(), ...upper..removeLast()];
  }
}

// ─── Draw order ───────────────────────────────────────────────────────────────

/// A stretch of a part used to tell whether two parts overlap on screen
/// and which is nearer there: projected ends, a radius on screen (world
/// units), and for body parts the world ends.
class _Occ {
  const _Occ(this.a, this.b, this.r, [this.wa, this.wb]);
  final _P a, b;
  final double r;
  final Vec3? wa, wb;

  double depthAt(double s) => a.depth + (b.depth - a.depth) * s;
  Vec3? worldAt(double s) => wa == null ? null : Vec3.lerp(wa!, wb!, s);
}

/// The rib cage or the pelvis as an elliptic cylinder. Its axis runs down
/// the middle, so comparing depths with the axis would put a near arm
/// held forward behind it; this asks which side of the body a point is on.
class _Torso {
  const _Torso(
    this.from,
    this.to,
    this.across,
    this.fwd, {
    required this.halfWidth,
    required this.halfDepth,
    this.offset = 0,
  });
  final Vec3 from, to, across, fwd;
  final double halfWidth, halfDepth, offset;

  /// Whether world point [q] is in front of this torso, seen from
  /// [toward]. A point straight beside it (an arm hanging at the side,
  /// seen from the front) counts as in front.
  /// Also says how sure that is (about 0 … 2).
  (bool, double) inFront(Vec3 q, Vec3 toward) {
    final axis = to - from;
    final len2 = axis.dot(axis);
    final s = len2 == 0 ? 0.0 : ((q - from).dot(axis) / len2).clamp(0.0, 1.0);
    final rel = q - Vec3.lerp(from, to, s) - fwd * offset;
    // In the ellipse's own units it is a circle: the point is in front
    // when it lies on the camera's side of the centre.
    final ux = rel.dot(across) / halfWidth, uy = rel.dot(fwd) / halfDepth;
    final cx = toward.dot(across) / halfWidth;
    final cy = toward.dot(fwd) / halfDepth;
    final nu = math.sqrt(ux * ux + uy * uy), nc = math.sqrt(cx * cx + cy * cy);
    if (nu < 1e-6 || nc < 1e-6) return (true, 0.1);
    final lean = (ux * cx + uy * cy) / (nu * nc) + 0.2;
    return (lean > 0, lean.abs() * 2);
  }
}

/// One body part with its muscles, or one prop: what the mannequin's
/// draw order arranges.
class _Group {
  _Group(
    this.kind, {
    this.side,
    this.near = false,
    this.facing = 1,
    required this.occ,
    this.torso,
    this.rank = 15,
  }) : id = side == null ? kind : '${side.name}.$kind';

  factory _Group.prop(_Item e, int index) {
    final pts = e.points;
    final w = e.world;
    const pad = 0.02;
    final List<_Occ> occ;
    switch (e.shape) {
      case _Shape.line:
        occ = [
          _Occ(
            pts.first,
            pts.last,
            (e.weight == _Weight.thin ? .012 : .025) + pad,
            w?.first,
            w?.last,
          ),
        ];
      case _Shape.polyline:
        occ = [
          for (var i = 0; i + 1 < pts.length; i++)
            _Occ(pts[i], pts[i + 1], 0.025 + pad, w?[i], w?[i + 1]),
        ];
      case _Shape.circle:
        occ = [_Occ(pts.first, pts.first, e.radius + pad, w?.first, w?.first)];
      case _Shape.polygon || _Shape.floor:
        var x = 0.0, y = 0.0;
        for (final q in pts) {
          x += q.x;
          y += q.y;
        }
        final c = _P(x / pts.length, y / pts.length, e.depth);
        var r = 0.0;
        for (final q in pts) {
          r = math.max(
            r,
            math.sqrt(math.pow(q.x - c.x, 2) + math.pow(q.y - c.y, 2)),
          );
        }
        occ = [_Occ(c, c, r + pad, w?.first, w?.first)];
    }
    return _Group('prop$index', occ: occ);
  }

  final String id;

  /// 'hips', 'chest', 'neck', 'head', 'arm', 'delt', 'fore', 'hand',
  /// 'thigh', 'shin', 'foot', or 'prop…'.
  final String kind;
  final Side? side;

  /// On the side nearer the camera over the whole loop.
  final bool near;

  /// How far this side of the body turns to the camera (-1 … 1).
  final double facing;
  final List<_Occ> occ;
  final _Torso? torso;

  /// Fixed back-to-front order of body parts, for when two overlapping
  /// parts are level.
  final int rank;

  /// Depth of the group's first item, for ties between props.
  double mid = 0;

  /// Props only: the hands gripping it (a bar runs through the fists).
  final heldBy = <Side>{};

  /// Marks which hands grip which props.
  static void markHeld(List<_Group> gs) {
    final hands = [
      for (final g in gs)
        if (g.kind == 'hand' && g.occ.first.wa != null) g,
    ];
    for (final g in gs) {
      if (g.body) continue;
      for (final h in hands) {
        final grip = h.occ.first.wa!;
        final holds = g.occ.any((o) {
          // Only bars and handles: a plate beside the fist isn't held.
          final a = o.wa, b = o.wb;
          if (a == null || b == null) return false;
          final ab = b - a;
          final len2 = ab.dot(ab);
          if (len2 < 1e-4) return false;
          final k = ((grip - a).dot(ab) / len2).clamp(0.0, 1.0);
          return (grip - Vec3.lerp(a, b, k)).length < 0.06;
        });
        if (holds) g.heldBy.add(h.side!);
      }
    }
  }

  bool get body => !kind.startsWith('prop');

  /// A part and the one it hangs from: the child draws over its parent.
  static const _child = {
    'chest': 'hips',
    'neck': 'chest',
    'head': 'neck',
    'delt': 'arm',
    'fore': 'arm',
    'hand': 'fore',
    'shin': 'thigh',
    'foot': 'shin',
  };

  static const _chains = [
    ['arm', 'delt', 'fore', 'hand'],
    ['thigh', 'shin', 'foot'],
  ];

  /// A limb and the torso it grows from: over it unless that side of the
  /// body is turned away.
  static const _root = {'arm': 'chest', 'delt': 'chest', 'thigh': 'hips'};

  /// Whether [a] draws over [b], and how sure that is (joined parts most,
  /// level parts least); null when the order makes no difference.
  static (bool, double)? over(_Group a, _Group b, Vec3 toward) {
    final joined = _joined(a, b) ?? _invert(_joined(b, a));
    if (joined != null) return (joined, 1000);

    // Where they come closest on screen, if they overlap there.
    double? slack;
    late double sa, sb;
    late _Occ oa, ob;
    for (final x in a.occ) {
      for (final y in b.occ) {
        final (d, s, t) = _closest(x.a, x.b, y.a, y.b);
        final room = x.r + y.r - d;
        if (room > 0 && (slack == null || room > slack)) {
          (slack, sa, sb, oa, ob) = (room, s, t, x, y);
        }
      }
    }
    if (slack == null) return null;

    // A gripped prop runs through the fist: the near hand and forearm
    // cover it, it covers the far ones.
    for (final (prop, limb, flip) in [(a, b, false), (b, a, true)]) {
      if (prop.body || !limb.body || !prop.heldBy.contains(limb.side)) continue;
      if (limb.kind != 'hand' && limb.kind != 'fore') continue;
      return (limb.near == flip, 500);
    }
    // Parts whose edges only just touch matter less.
    final reach = (slack / 0.04).clamp(0.1, 1.0);

    if (a.torso != null && b.torso == null) {
      final q = ob.worldAt(sb);
      if (q != null) {
        final (front, sure) = a.torso!.inFront(q, toward);
        return (!front, sure * reach);
      }
    }
    if (b.torso != null && a.torso == null) {
      final q = oa.worldAt(sa);
      if (q != null) {
        final (front, sure) = b.torso!.inFront(q, toward);
        return (front, sure * reach);
      }
    }
    final d = oa.depthAt(sa) - ob.depthAt(sb);
    // An arm hangs outside the leg on its side, so they only swap when
    // one is clearly in front (a hand reaching across the shin).
    final armAndLeg =
        a.side != null &&
        a.side == b.side &&
        _chains[0].contains(a.kind) != _chains[0].contains(b.kind);
    if (d.abs() > (armAndLeg ? 0.06 : 0.015)) {
      return (d > 0, d.abs() * 10 * reach);
    }
    // Level: a fixed order, so a hand gripping a bar doesn't flicker.
    const level = 0.05;
    if (a.body && b.body) return (a.rank > b.rank, level);
    if (a.body) return (a.near, level);
    if (b.body) return (!b.near, level);
    return (a.mid > b.mid, level);
  }

  static bool? _invert(bool? v) => v == null ? null : !v;

  /// Whether [x] draws over [y] because they are joined; null otherwise.
  static bool? _joined(_Group x, _Group y) {
    if (x.side != null && y.side != null && x.side != y.side) return null;
    if (_child[x.kind] == y.kind) return true;
    if (x.kind == 'head' && y.kind == 'chest') return true;
    // Along one arm or one leg the outer part covers the inner one, so a
    // forearm folding past the shoulder doesn't flicker over and under.
    if (x.side != null && x.side == y.side) {
      for (final chain in _chains) {
        final i = chain.indexOf(x.kind), j = chain.indexOf(y.kind);
        if (i >= 0 && j >= 0) return i > j;
      }
    }
    if (_root[x.kind] == y.kind) return x.facing > -0.25;
    return null;
  }

  /// Closest points of segments p1q1 and p2q2 on screen: the distance and
  /// where along each (0 … 1) they are.
  static (double, double, double) _closest(_P p1, _P q1, _P p2, _P q2) {
    final d1x = q1.x - p1.x, d1y = q1.y - p1.y;
    final d2x = q2.x - p2.x, d2y = q2.y - p2.y;
    final rx = p1.x - p2.x, ry = p1.y - p2.y;
    final a = d1x * d1x + d1y * d1y, e = d2x * d2x + d2y * d2y;
    final f = d2x * rx + d2y * ry;
    const tiny = 1e-12;
    double s, t;
    if (a <= tiny && e <= tiny) {
      s = 0;
      t = 0;
    } else if (a <= tiny) {
      s = 0;
      t = (f / e).clamp(0.0, 1.0);
    } else {
      final c = d1x * rx + d1y * ry;
      if (e <= tiny) {
        t = 0;
        s = (-c / a).clamp(0.0, 1.0);
      } else {
        final b = d1x * d2x + d1y * d2y;
        final denom = a * e - b * b;
        s = denom > tiny ? ((b * f - c * e) / denom).clamp(0.0, 1.0) : 0.0;
        t = (b * s + f) / e;
        if (t < 0) {
          t = 0;
          s = (-c / a).clamp(0.0, 1.0);
        } else if (t > 1) {
          t = 1;
          s = ((b - c) / a).clamp(0.0, 1.0);
        }
      }
    }
    final dx = p1.x + d1x * s - (p2.x + d2x * t);
    final dy = p1.y + d1y * s - (p2.y + d2y * t);
    return (math.sqrt(dx * dx + dy * dy), s, t);
  }
}

/// Which arm and which leg are nearer the camera, judged over the whole
/// loop so a figure seen nearly head-on doesn't swap sides mid-rep.
final _nearCache = Expando<(bool, bool)>();

(bool, bool) _nearSides(ExerciseMotion m, _Camera cam) => _nearCache[m] ??= () {
  var arm = 0.0, leg = 0.0;
  const samples = 8;
  for (var i = 0; i < samples; i++) {
    final s = m.skeletonAt(i / samples);
    arm += cam.project(s.rShoulder).depth - cam.project(s.lShoulder).depth;
    leg += cam.project(s.rHip).depth - cam.project(s.lHip).depth;
  }
  return (arm >= 0, leg >= 0);
}();

/// The mannequin's parts and held props at [t], back to front, and the
/// pairs of them that overlap on screen. [byMiddle] gives the old order by
/// the depth of each part's middle, for comparison.
@visibleForTesting
({List<String> order, Set<String> overlaps}) debugMannequinOrder(
  ExerciseMotion m,
  double t, {
  bool byMiddle = false,
}) {
  final cam = _Camera(m.view, m.tilt);
  final items = _Scene.build(m, cam, t, FigureStyle.mannequin).items;
  final drawn = byMiddle
      ? _Scene.byDepth(items)
      : _Scene.ordered(items, cam.toward);
  final groups = <_Group>{};
  var props = 0;
  final propGroups = <_Item, _Group>{};
  for (final e in items) {
    if (e.layer == 0 || e.group != null) continue;
    propGroups[e] = _Group.prop(e, props++);
  }
  final order = <String>[];
  for (final e in drawn) {
    if (e.layer == 0) continue;
    final g = e.group ?? propGroups[e]!;
    if (groups.add(g)) order.add(g.id);
  }
  final list = groups.toList();
  final overlaps = <String>{};
  for (var i = 0; i < list.length; i++) {
    for (var j = i + 1; j < list.length; j++) {
      final a = list[i], b = list[j];
      final touch = a.occ.any(
        (x) => b.occ.any(
          (y) => _Group._closest(x.a, x.b, y.a, y.b).$1 < x.r + y.r,
        ),
      );
      if (touch) {
        final ids = [a.id, b.id]..sort();
        overlaps.add(ids.join('|'));
      }
    }
  }
  return (order: order, overlaps: overlaps);
}

// ─── Mannequin ────────────────────────────────────────────────────────────────

/// Where a muscle shows on the mannequin: a part, the way it faces, and how
/// far along the part it runs (0 at the joint nearer the body).
enum _Part { chest, belly, hips, upperArm, forearm, thigh, shin, delt, neck }

enum _Face { front, back, outside, inside, whole }

class _Spot {
  final _Part part;
  final _Face face;
  final double from, to;
  const _Spot(this.part, this.face, [this.from = 0.15, this.to = 0.85]);
}

const Map<String, List<_Spot>> _muscleSpots = {
  'Chest': [_Spot(_Part.chest, _Face.front, 0.5, 0.9)],
  'Lats': [_Spot(_Part.chest, _Face.outside, 0.1, 0.75)],
  'Upper Back': [_Spot(_Part.chest, _Face.back, 0.55, 0.95)],
  'Traps': [
    _Spot(_Part.chest, _Face.back, 0.85, 1.05),
    _Spot(_Part.neck, _Face.back),
  ],
  'Spinal Erectors': [_Spot(_Part.belly, _Face.back, 0.0, 1.0)],
  'Abs': [_Spot(_Part.belly, _Face.front, 0.1, 0.95)],
  'Obliques': [_Spot(_Part.belly, _Face.outside, 0.2, 0.9)],
  'Front Delts': [_Spot(_Part.delt, _Face.front)],
  'Side Delts': [_Spot(_Part.delt, _Face.outside)],
  'Rear Delts': [_Spot(_Part.delt, _Face.back)],
  'Biceps': [_Spot(_Part.upperArm, _Face.front, 0.3, 0.9)],
  'Triceps': [_Spot(_Part.upperArm, _Face.back, 0.15, 0.85)],
  'Forearms': [_Spot(_Part.forearm, _Face.whole, 0.1, 0.7)],
  'Quads': [_Spot(_Part.thigh, _Face.front, 0.15, 0.9)],
  'Hamstrings': [_Spot(_Part.thigh, _Face.back, 0.15, 0.85)],
  'Glutes': [_Spot(_Part.hips, _Face.back, 0.0, 1.0)],
  'Adductors': [_Spot(_Part.thigh, _Face.inside, 0.05, 0.6)],
  'Abductors': [_Spot(_Part.hips, _Face.outside, 0.0, 1.0)],
  'Hip Flexors': [_Spot(_Part.hips, _Face.front, 0.3, 1.0)],
  'Calves': [_Spot(_Part.shin, _Face.back, 0.1, 0.55)],
  'Neck': [_Spot(_Part.neck, _Face.whole)],
};

/// Builds the solid figure: tapered limbs, a rib cage and a pelvis, hands
/// and feet, with the exercise's muscles drawn on the parts they belong to
/// (primary in the accent, secondary dimmer).
class _Mannequin {
  _Mannequin(this.m, this.s, this.cam, this.items);

  final ExerciseMotion m;
  final Skeleton s;
  final _Camera cam;
  final List<_Item> items;

  _P p(Vec3 v) => cam.project(v);

  // Radii in world units (about a 1.75 m person).
  static const _arm = (0.05, 0.037), _fore = (0.039, 0.027);
  static const _thigh = (0.078, 0.05), _shin = (0.05, 0.031);

  /// The silhouette of a tapered capsule from [a] (radius [ra]) to [b].
  List<_P> capsule(Vec3 a, Vec3 b, double ra, double rb) {
    final pa = p(a), pb = p(b);
    return _Scene._hull([
      for (var i = 0; i < 16; i++) ...[
        _P(
          pa.x + ra * math.cos(i * math.pi / 8),
          pa.y + ra * math.sin(i * math.pi / 8),
          pa.depth,
        ),
        _P(
          pb.x + rb * math.cos(i * math.pi / 8),
          pb.y + rb * math.sin(i * math.pi / 8),
          pb.depth,
        ),
      ],
    ]);
  }

  /// The silhouette of stacked elliptical rings around the torso axis:
  /// each ring is (height as a share of the torso, half width, half depth,
  /// forward offset).
  List<_P> rings(
    Vec3 base,
    Vec3 up,
    Vec3 across,
    Vec3 fwd,
    List<(double, double, double, double)> spec,
  ) {
    return _Scene._hull([
      for (final (h, w, d, f) in spec)
        for (var i = 0; i < 14; i++)
          p(
            base +
                up * (h * Body.torso) +
                fwd * f +
                across * (w * math.cos(i * math.pi / 7)) +
                fwd * (d * math.sin(i * math.pi / 7)),
          ),
    ]);
  }

  double depthOf(Vec3 a, Vec3 b) => (p(a).depth + p(b).depth) / 2;

  /// How much a world direction points at the camera (-1 away … 1 toward).
  double facingCamera(Vec3 dir) => p(dir).depth - p(Vec3.zero).depth;

  /// Adds one body part ([shape], unless it only carries muscles clipped
  /// to [clipTo]) and the exercise's muscles that sit on it.
  void part(
    List<_P> shape,
    double depth,
    _Role role, {
    List<_P>? clipTo,
    required _Group group,
    required _Part part,
    required Vec3 a,
    required Vec3 b,
    required double r,
    required Vec3 front,
    required Vec3 out,
  }) {
    if (clipTo == null) {
      items.add(
        _Item(
          _Shape.polygon,
          shape,
          role: role,
          weight: _Weight.skin,
          depth: depth,
          halo: true,
          pad: 0.09,
          group: group,
        ),
      );
    }
    final near = role == _Role.body || role == _Role.target;
    for (final (muscles, primary) in [
      (m.primary, true),
      (m.secondary, false),
    ]) {
      for (final name in muscles) {
        for (final spot in _muscleSpots[name] ?? const <_Spot>[]) {
          if (spot.part != part) continue;
          if (!primary && !near) continue;
          final dir = switch (spot.face) {
            _Face.front => front,
            _Face.back => front * -1,
            _Face.outside => out,
            _Face.inside => out * -1,
            _Face.whole => Vec3.zero,
          };
          // A muscle facing straight away from the camera is hidden.
          if (spot.face != _Face.whole && facingCamera(dir) < -0.75) continue;
          final from = Vec3.lerp(a, b, spot.from);
          final to = Vec3.lerp(a, b, spot.to);
          final off = dir * (r * 0.55);
          final rr = spot.face == _Face.whole ? r * 1.2 : r * 0.72;
          items.add(
            _Item(
              _Shape.polygon,
              capsule(from + off, to + off, rr, rr * 0.85),
              role: primary && near ? _Role.target : _Role.targetFar,
              weight: _Weight.skin,
              depth: depth + 0.0005,
              clip: clipTo ?? shape,
              pad: 0,
              group: group,
            ),
          );
        }
      }
    }
  }

  void build() {
    final up = (s.neck - s.pelvis).unit;
    Vec3 flat(Vec3 v) => (v - up * v.dot(up)).unit;
    final across = flat(s.rShoulder - s.lShoulder);
    final hipAcross = flat(s.rHip - s.lHip);
    final fwd = up.cross(across).unit;
    final hipFwd = up.cross(hipAcross).unit;
    final toward = cam.toward;

    // Near and far are judged over the whole loop so colours never swap.
    final (rightArmNear, rightLegNear) = _nearSides(m, cam);

    // Each part's stretch for the draw order; its radius covers the
    // widest point and the halo.
    const pad = 0.02;
    _Occ occ(Vec3 a, Vec3 b, double r) => _Occ(p(a), p(b), r + pad, a, b);

    // Torso: a pelvis block and a rib cage.
    final hipsFrom = s.pelvis + up * (-0.1 * Body.torso);
    final hipsTo = s.pelvis + up * (0.42 * Body.torso);
    final hips = _Group(
      'hips',
      occ: [occ(hipsFrom, hipsTo, 0.135)],
      torso: _Torso(
        hipsFrom,
        hipsTo,
        hipAcross,
        hipFwd,
        halfWidth: 0.135,
        halfDepth: 0.09,
      ),
      rank: 10,
    );
    final chestFrom = s.pelvis + up * (0.38 * Body.torso);
    // Short of the narrow top ring: the delts and the neck cover that.
    final chestTo = s.pelvis + up * (0.93 * Body.torso);
    final chestGroup = _Group(
      'chest',
      occ: [occ(chestFrom, chestTo, 0.15)],
      torso: _Torso(
        chestFrom,
        chestTo,
        across,
        fwd,
        halfWidth: 0.15,
        halfDepth: 0.1,
        offset: 0.015,
      ),
      rank: 11,
    );
    final neckTop = Vec3.lerp(s.neck, s.head, 0.6);
    final neck = _Group('neck', occ: [occ(s.neck, neckTop, 0.045)], rank: 12);
    final head = _Group(
      'head',
      occ: [occ(s.head, s.head, Body.headRadius)],
      rank: 13,
    );

    final torsoDepth = depthOf(s.pelvis, s.neck) - 0.03;
    part(
      rings(s.pelvis, up, hipAcross, hipFwd, const [
        (-0.1, 0.105, 0.075, -0.005),
        (0.04, 0.135, 0.092, -0.01),
        (0.22, 0.125, 0.085, 0.0),
        (0.42, 0.112, 0.082, 0.005),
      ]),
      torsoDepth - 0.001,
      _Role.body,
      group: hips,
      part: _Part.hips,
      a: s.pelvis + up * (-0.05),
      b: s.pelvis + up * 0.12,
      r: 0.11,
      front: hipFwd,
      out: hipAcross,
    );
    final chest = rings(s.pelvis, up, across, fwd, const [
      (0.38, 0.112, 0.082, 0.005),
      (0.6, 0.135, 0.1, 0.018),
      (0.78, 0.15, 0.104, 0.022),
      (0.93, 0.152, 0.088, 0.01),
      (1.02, 0.11, 0.065, 0.0),
    ]);
    part(
      chest,
      torsoDepth,
      _Role.body,
      group: chestGroup,
      part: _Part.chest,
      a: s.pelvis + up * (0.5 * Body.torso),
      b: s.neck,
      r: 0.12,
      front: fwd,
      out: across,
    );
    // Lats sit on both sides of the back.
    for (final side in Side.values) {
      final sideOut = across * side.sign.toDouble();
      part(
        const [],
        torsoDepth,
        _Role.body,
        clipTo: chest,
        group: chestGroup,
        part: _Part.chest,
        a: s.pelvis + up * (0.42 * Body.torso),
        b: s.shoulder(side) - up * 0.06,
        r: 0.1,
        front: fwd * -0.4 + sideOut,
        out: sideOut,
      );
    }
    // The belly (abs, erectors) shares the rib cage outline.
    part(
      const [],
      torsoDepth + 0.0002,
      _Role.body,
      clipTo: chest,
      group: chestGroup,
      part: _Part.belly,
      a: s.pelvis + up * (0.1 * Body.torso),
      b: s.pelvis + up * (0.55 * Body.torso),
      r: 0.11,
      front: fwd,
      out: across,
    );
    // Neck and head.
    part(
      capsule(s.neck - up * 0.02, neckTop, 0.045, 0.04),
      torsoDepth + 0.01,
      _Role.body,
      group: neck,
      part: _Part.neck,
      a: s.neck,
      b: s.head,
      r: 0.045,
      front: fwd,
      out: across,
    );
    items.add(
      _Item(
        _Shape.circle,
        [p(s.head)],
        role: _Role.body,
        radius: Body.headRadius,
        halo: true,
        depth: torsoDepth + 0.02,
        pad: Body.headRadius + 0.02,
        group: head,
      ),
    );

    for (final side in Side.values) {
      final armNear = (side == Side.right) == rightArmNear;
      final legNear = (side == Side.right) == rightLegNear;
      final out = across * side.sign.toDouble();
      final hipOut = hipAcross * side.sign.toDouble();
      final armRole = armNear ? _Role.body : _Role.far;
      final legRole = legNear ? _Role.body : _Role.far;
      final armFacing = toward.dot(out), legFacing = toward.dot(hipOut);
      // Back to front when two parts are level: the far limbs, the torso,
      // then the near limbs.
      _Group limb(String kind, bool near, double facing, int rank, _Occ o) =>
          _Group(
            kind,
            side: side,
            near: near,
            facing: facing,
            occ: [o],
            rank: near ? 20 + rank : 6 - rank,
          );
      // Front of a limb: its direction turned a quarter about the body's
      // left-right axis (the biceps side of an arm, the quads of a thigh).
      Vec3 frontOf(Vec3 a, Vec3 b, Vec3 axis) {
        final f = axis.cross((b - a).unit);
        return f.length < 1e-6 ? fwd : f.unit;
      }

      final sh = s.shoulder(side), el = s.elbow(side), ha = s.hand(side);
      final hi = s.hip(side), kn = s.knee(side), an = s.ankle(side);
      final toe = s.toe(side), heel = s.heel(side);
      final armFront = frontOf(sh, el, across);
      final foreFront = frontOf(el, ha, across);
      final thighFront = frontOf(hi, kn, hipAcross);
      final shinFront = frontOf(kn, an, hipAcross);
      final handDir = (ha - el).unit;
      final handFrom = ha - handDir * 0.01, handTo = ha + handDir * 0.055;
      final deltTo = Vec3.lerp(sh, el, 0.3);

      part(
        capsule(sh, el, _arm.$1, _arm.$2),
        depthOf(sh, el),
        armRole,
        group: limb('arm', armNear, armFacing, 3, occ(sh, el, _arm.$1)),
        part: _Part.upperArm,
        a: sh,
        b: el,
        r: _arm.$1 * 0.9,
        front: armFront,
        out: out,
      );
      // Deltoid cap over the shoulder joint.
      part(
        capsule(sh - up * 0.01, deltTo, 0.058, 0.045),
        depthOf(sh, el),
        armRole,
        group: limb('delt', armNear, armFacing, 4, occ(sh, deltTo, 0.058)),
        part: _Part.delt,
        a: sh,
        b: deltTo,
        r: 0.05,
        front: armFront,
        out: out,
      );
      part(
        capsule(el, ha, _fore.$1, _fore.$2),
        depthOf(el, ha),
        armRole,
        group: limb('fore', armNear, armFacing, 5, occ(el, ha, _fore.$1)),
        part: _Part.forearm,
        a: el,
        b: ha,
        r: _fore.$1,
        front: foreFront,
        out: out,
      );
      // Hand: a short paddle past the grip point.
      items.add(
        _Item(
          _Shape.polygon,
          capsule(handFrom, handTo, 0.03, 0.026),
          role: armRole,
          weight: _Weight.skin,
          depth: depthOf(el, ha),
          halo: true,
          group: limb(
            'hand',
            armNear,
            armFacing,
            6,
            occ(handFrom, handTo, 0.03),
          ),
        ),
      );
      part(
        capsule(hi, kn, _thigh.$1, _thigh.$2),
        depthOf(hi, kn),
        legRole,
        group: limb('thigh', legNear, legFacing, 0, occ(hi, kn, _thigh.$1)),
        part: _Part.thigh,
        a: hi,
        b: kn,
        r: _thigh.$1 * 0.9,
        front: thighFront,
        out: hipOut,
      );
      part(
        capsule(kn, an, _shin.$1, _shin.$2),
        depthOf(kn, an),
        legRole,
        group: limb('shin', legNear, legFacing, 1, occ(kn, an, _shin.$1)),
        part: _Part.shin,
        a: kn,
        b: an,
        r: _shin.$1,
        front: shinFront,
        out: hipOut,
      );
      items.add(
        _Item(
          _Shape.polygon,
          capsule(heel, toe, 0.036, 0.024),
          role: legRole,
          weight: _Weight.skin,
          depth: depthOf(heel, toe),
          halo: true,
          group: limb('foot', legNear, legFacing, 2, occ(heel, toe, 0.036)),
        ),
      );
    }
  }
}
