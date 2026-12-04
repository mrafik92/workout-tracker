import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import 'ui/ui.dart';

/// Brief green checkmark that pops and fades — for task completion.
void showTaskDoneFlash(BuildContext context) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TaskDoneFlash(
      onRemove: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

/// Full-screen celebration overlay — for finishing a workout.
/// Returns when the overlay has dismissed itself (caller can then pop the route).
Future<void> showWorkoutCompleteOverlay(BuildContext context, String wodName) {
  final completer = Completer<void>();
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _WorkoutCompleteOverlay(
      wodName: wodName,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (!completer.isCompleted) completer.complete();
      },
    ),
  );
  overlay.insert(entry);
  return completer.future;
}

// ─── Task done flash ───────────────────────────────────────────────────────────

class _TaskDoneFlash extends StatefulWidget {
  final VoidCallback onRemove;
  const _TaskDoneFlash({required this.onRemove});

  @override
  State<_TaskDoneFlash> createState() => _TaskDoneFlashState();
}

class _TaskDoneFlashState extends State<_TaskDoneFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    // Scale: pop up with slight overshoot, then settle
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.25,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 15,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 35),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 20),
    ]).animate(_ctrl);

    // Opacity: fully visible then fade out at the end
    _opacity = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 80),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 20,
      ),
    ]).animate(_ctrl);

    _ctrl.forward().whenComplete(widget.onRemove);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) => Opacity(
            opacity: _opacity.value,
            child: Transform.scale(
              scale: _scale.value,
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: c.success,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_rounded, color: c.onSolid, size: 52),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── PR overlay ───────────────────────────────────────────────────────────────

/// Animated overlay card shown when a new personal record is logged.
/// Returns when the overlay has dismissed itself (tap or 3-second auto-dismiss).
Future<void> showPrOverlay(
  BuildContext context, {
  required String exerciseName,
  double newWeightKg = 0,
  int reps = 0,
  double? oldWeightKg,
  bool isBodyweight = false,
  int? oldReps,
  int? newDurationSeconds,
  int? oldDurationSeconds,
}) {
  final completer = Completer<void>();
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _PrOverlay(
      exerciseName: exerciseName,
      newWeightKg: newWeightKg,
      reps: reps,
      oldWeightKg: oldWeightKg,
      isBodyweight: isBodyweight,
      oldReps: oldReps,
      newDurationSeconds: newDurationSeconds,
      oldDurationSeconds: oldDurationSeconds,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (!completer.isCompleted) completer.complete();
      },
    ),
  );
  overlay.insert(entry);
  return completer.future;
}

class _PrOverlay extends StatefulWidget {
  final String exerciseName;
  final double newWeightKg;
  final int reps;
  final double? oldWeightKg;
  final bool isBodyweight;
  final int? oldReps;
  final int? newDurationSeconds;
  final int? oldDurationSeconds;
  final VoidCallback onDone;
  const _PrOverlay({
    required this.exerciseName,
    required this.newWeightKg,
    required this.reps,
    required this.oldWeightKg,
    this.isBodyweight = false,
    this.oldReps,
    this.newDurationSeconds,
    this.oldDurationSeconds,
    required this.onDone,
  });
  @override
  State<_PrOverlay> createState() => _PrOverlayState();
}

class _PrOverlayState extends State<_PrOverlay> with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _confettiCtrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;
  Timer? _autoTimer;
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );
    _scale = CurvedAnimation(parent: _ctrl, curve: const ElasticOutCurve(0.7));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _particles = List.generate(80, (_) => _Particle());
    _ctrl.forward();
    _confettiCtrl.forward();
    _autoTimer = Timer(const Duration(seconds: 3), widget.onDone);
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _ctrl.dispose();
    _confettiCtrl.dispose();
    super.dispose();
  }

  String _fmtW(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  String _fmtSec(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final isTimed = widget.newDurationSeconds != null;
    final isBw = widget.isBodyweight;
    final delta = widget.oldWeightKg != null && widget.oldWeightKg! > 0
        ? widget.newWeightKg - widget.oldWeightKg!
        : null;
    final repsDelta = isBw && widget.oldReps != null && widget.oldReps! > 0
        ? widget.reps - widget.oldReps!
        : null;
    final durationDelta =
        isTimed &&
            widget.oldDurationSeconds != null &&
            widget.oldDurationSeconds! > 0
        ? widget.newDurationSeconds! - widget.oldDurationSeconds!
        : null;

    // The record itself: the number in `stat`, its unit in `meta`.
    final (String value, String? unit) = isTimed
        ? (_fmtSec(widget.newDurationSeconds!), null)
        : isBw
        ? ('${widget.reps}', 'reps')
        : (_fmtW(widget.newWeightKg), 'kg');

    final String? gain;
    if (!isTimed && !isBw && delta != null && delta > 0) {
      gain = '+${_fmtW(delta)} kg from ${_fmtW(widget.oldWeightKg!)} kg';
    } else if (isBw && repsDelta != null && repsDelta > 0) {
      gain = '+$repsDelta reps from ${widget.oldReps} reps';
    } else if (isTimed && durationDelta != null && durationDelta > 0) {
      gain = '+${durationDelta}s from ${_fmtSec(widget.oldDurationSeconds!)}';
    } else {
      gain = null;
    }

    // An overlay entry has no Material above it: give the text the theme.
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: widget.onDone,
        child: AnimatedBuilder(
          animation: _fade,
          builder: (_, child) => ColoredBox(
            color: c.scrimAt(_fade.value),
            child: child,
          ),
          child: Stack(
            children: [
              // Confetti layer: gold and neutrals only.
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _confettiCtrl,
                    builder: (_, child) => CustomPaint(
                      painter: _ConfettiPainter(
                        _particles,
                        _confettiCtrl.value,
                        c.confetti,
                      ),
                    ),
                  ),
                ),
              ),
              // Card
              Center(
                child: ScaleTransition(
                  scale: _scale,
                  child: GestureDetector(
                    onTap: () {},
                    child: Container(
                      width: 280,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.xl,
                        AppSpace.xl,
                        AppSpace.xl,
                        AppSpace.lg,
                      ),
                      decoration: BoxDecoration(
                        color: c.sheetSurface,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: c.wash(c.gold, 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.emoji_events_rounded,
                              size: 32,
                              color: c.gold,
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Text(
                            'NEW PR',
                            style: t.eyebrow.copyWith(color: c.gold),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: value, style: t.stat),
                                if (unit != null)
                                  TextSpan(text: ' $unit', style: t.meta),
                              ],
                            ),
                          ),
                          if (gain != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              gain,
                              style: t.meta.copyWith(
                                color: c.gold,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            (isTimed || isBw)
                                ? widget.exerciseName
                                : '${widget.exerciseName} · ${widget.reps} reps',
                            textAlign: TextAlign.center,
                            style: t.meta,
                          ),
                          const SizedBox(height: AppSpace.xl),
                          PrimaryButton(
                            label: 'Keep it up',
                            onPressed: widget.onDone,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Confetti ─────────────────────────────────────────────────────────────────

class _Particle {
  final double x;
  final double y;
  final double vx;
  final double vy;
  final int colorIndex;
  final double size;
  final double angle;
  final double spin;

  _Particle()
    : x = Random().nextDouble(),
      y = -0.1 - Random().nextDouble() * 0.4,
      vx = (Random().nextDouble() - 0.5) * 0.5,
      vy = 0.5 + Random().nextDouble() * 0.8,
      colorIndex = Random().nextInt(6),
      size = 6 + Random().nextDouble() * 8,
      angle = Random().nextDouble() * pi * 2,
      spin = (Random().nextDouble() - 0.5) * 12;
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> particles;
  final double t;

  final List<Color> palette;

  _ConfettiPainter(this.particles, this.t, this.palette);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in particles) {
      final px = (p.x + p.vx * t) * size.width;
      final py = (p.y + p.vy * t) * size.height;
      if (py > size.height + 20) continue;
      final opacity = t < 0.7 ? 1.0 : 1.0 - ((t - 0.7) / 0.3);
      paint.color = palette[p.colorIndex % palette.length].withValues(
        alpha: opacity.clamp(0.0, 1.0),
      );
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(p.angle + p.spin * t);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.5,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// ─── Workout complete overlay ──────────────────────────────────────────────────

class _WorkoutCompleteOverlay extends StatefulWidget {
  final String wodName;
  final VoidCallback onDone;
  const _WorkoutCompleteOverlay({required this.wodName, required this.onDone});

  @override
  State<_WorkoutCompleteOverlay> createState() =>
      _WorkoutCompleteOverlayState();
}

class _WorkoutCompleteOverlayState extends State<_WorkoutCompleteOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );

    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);

    _ctrl.forward().whenComplete(() {
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted) widget.onDone();
      });
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _fade,
          builder: (_, child) => ColoredBox(
            color: c.scrimAt(_fade.value),
            child: child,
          ),
          child: Center(
            child: ScaleTransition(
              scale: _scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: c.success,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      color: c.onSolid,
                      size: 56,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  Text('Workout complete', style: t.title),
                  const SizedBox(height: AppSpace.xs),
                  Text(widget.wodName, style: t.meta),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
