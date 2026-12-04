import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';

/// The ink a session view paints with: the colours that read on the surface
/// behind it (the iron ground, or one of the floods). [StateFlood] provides
/// one per copy of its child; session views take every colour from
/// `SessionInk.of(context)` and never from the theme directly, so the text
/// flips where the level crosses it.
///
/// ```dart
/// final ink = SessionInk.of(context);
/// Text('Rest', style: context.type.meta.copyWith(color: ink.muted));
/// ```
class SessionInk extends InheritedWidget {
  const SessionInk({
    super.key,
    required this.colors,
    this.onFlood = false,
    required super.child,
  });

  /// The surface and its ink.
  final FloodColors colors;

  /// True in the flood copy, false on the iron ground. For the rare case a
  /// view must differ between the two (it should not change layout).
  final bool onFlood;

  /// The surface behind this copy.
  Color get background => colors.flood;

  /// Titles, numerals, body text.
  Color get text => colors.text;

  /// Labels and metadata.
  Color get muted => colors.muted;

  /// Secondary buttons, chips, steppers and tracks.
  Color get inset => colors.inset;

  /// The primary button's fill, its label, and its secondary line.
  Color get primary => colors.primary;
  Color get onPrimary => colors.onPrimary;
  Color get onPrimaryMuted => colors.onPrimaryMuted;

  /// Ripple and pressed overlay on controls in this ink.
  Color get pressedOverlay => text.withValues(alpha: 0.12);

  /// The iron ground, used when no [SessionInk] is above the caller.
  static const ground = SessionInk(
    colors: FloodColors.ground,
    child: SizedBox.shrink(),
  );

  /// The nearest ink, or [ground] when there is none (a view pumped on its
  /// own in a test).
  static SessionInk of(BuildContext context) => maybeOf(context) ?? ground;

  /// The nearest ink, or null.
  static SessionInk? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionInk>();

  @override
  bool updateShouldNotify(SessionInk oldWidget) =>
      colors != oldWidget.colors || onFlood != oldWidget.onFlood;
}

/// A session stage with a colour level behind it (session spec §3 and §7
/// "The flood"). The level is the timer: 1 fills the whole area, 0 shows
/// only the iron ground. It rises from the bottom edge.
///
/// [child] is built **twice**: once on the [ground] with the ground's
/// [SessionInk], and once on [flood] with the flood's ink, clipped to the
/// level. That is what flips the text where the level crosses it. Both
/// copies get the same constraints, so they lay out identically.
///
/// Rules for the child:
/// - **It must not hold a `GlobalKey`** (it exists twice in the tree), and
///   must lay out the same whatever its ink.
/// - It never paints its own background; it takes every colour from
///   [SessionInk.of].
///
/// The flood copy is excluded from semantics and focus, so a screen reader
/// and the keyboard see the child once. Taps land on whichever copy is
/// visible at that point (the clip also bounds hit testing), and both copies
/// carry the same callbacks.
///
/// [level] is a [ValueListenable] so only the clip repaints as it moves;
/// pass the stage's `AnimationController` (an [Animation] is a
/// [ValueListenable]) or `AlwaysStoppedAnimation(0.5)` for a fixed level.
/// A null [flood] shows the ground alone (Lift, Finish) and keeps the
/// ground copy's state when a flood comes and goes.
class StateFlood extends StatelessWidget {
  const StateFlood({
    super.key,
    required this.flood,
    required this.level,
    required this.child,
    this.ground,
  });

  /// The flood colour set, e.g. `context.floods.rest`; null for none.
  final FloodColors? flood;

  /// How full the flood is, 0 to 1 (clamped).
  final ValueListenable<double> level;

  /// The surface above the level; defaults to `context.floods.ground`.
  final FloodColors? ground;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final groundColors = ground ?? context.floods.ground;
    final flood = this.flood;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: groundColors.flood,
          child: SessionInk(colors: groundColors, child: child),
        ),
        if (flood != null)
          ExcludeSemantics(
            child: ExcludeFocus(
              child: ClipRect(
                clipper: _LevelClipper(level),
                child: RepaintBoundary(
                  child: ColoredBox(
                    color: flood.flood,
                    child: SessionInk(
                      colors: flood,
                      onFlood: true,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The part of the box under the level, measured from the bottom.
class _LevelClipper extends CustomClipper<Rect> {
  _LevelClipper(this.level) : super(reclip: level);

  final ValueListenable<double> level;

  @override
  Rect getClip(Size size) {
    final height = size.height * level.value.clamp(0.0, 1.0);
    return Rect.fromLTRB(0, size.height - height, size.width, size.height);
  }

  @override
  bool shouldReclip(_LevelClipper oldClipper) => oldClipper.level != level;
}
