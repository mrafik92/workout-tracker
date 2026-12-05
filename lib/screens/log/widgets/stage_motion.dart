import 'package:flutter/widgets.dart';

import '../../../theme/app_theme.dart';

/// The level of a Rest or Set up that rises before it drains (motion spec
/// §5 "Done → Rest or Set up"): from [from] to [peak] over [rise] on
/// [AppMotion.weight], then linearly down to 0, reaching it at [total]. The
/// rise is taken out of the drain, so the level is empty exactly when the
/// countdown that started with it ends (spec §4 "Timers stay honest").
///
/// Drive the stage's level controller with it through
/// `AnimationController.animateWith`, so one ticker moves the whole curve.
class RiseThenDrain extends Simulation {
  RiseThenDrain({
    required this.from,
    required this.peak,
    required Duration rise,
    required Duration total,
  })  : assert(rise < total),
        _rise = rise.inMicroseconds / Duration.microsecondsPerSecond,
        _total = total.inMicroseconds / Duration.microsecondsPerSecond;

  /// Where the level starts: 0 from Lift, the hold's level from Hold.
  final double from;

  /// Where the rise ends: the share of the stage still to run (1 when it
  /// has just begun).
  final double peak;

  final double _rise;
  final double _total;

  @override
  double x(double time) {
    if (time <= 0) return from;
    if (time < _rise) {
      return from + (peak - from) * AppMotion.weight.transform(time / _rise);
    }
    if (time >= _total) return 0;
    return peak * (1 - (time - _rise) / (_total - _rise));
  }

  @override
  double dx(double time) {
    if (time < _rise || time >= _total) return 0;
    return -peak / (_total - _rise);
  }

  @override
  bool isDone(double time) => time >= _total;
}

/// The chalk that rises over Ready after Start or Resume and drains away
/// from the first stage (motion spec §5 "Start"): a [color] panel filling
/// the box from the bottom edge up to [level] (0 to 1). It never takes
/// taps: the host ignores input itself, for the length of the rise only.
class RevealCurtain extends StatelessWidget {
  const RevealCurtain({super.key, required this.level, required this.color});

  /// How much of the box the chalk covers, from the bottom.
  final Animation<double> level;

  /// The chalk: the Set up flood, `context.floods.setUp.flood`.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          clipper: _FromBottomClipper(level),
          child: ColoredBox(color: color, child: const SizedBox.expand()),
        ),
      ),
    );
  }
}

class _FromBottomClipper extends CustomClipper<Rect> {
  _FromBottomClipper(this.level) : super(reclip: level);

  final Animation<double> level;

  @override
  Rect getClip(Size size) {
    final height = size.height * level.value.clamp(0.0, 1.0);
    return Rect.fromLTRB(0, size.height - height, size.width, size.height);
  }

  @override
  bool shouldReclip(_FromBottomClipper oldClipper) => oldClipper.level != level;
}
