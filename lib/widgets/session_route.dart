import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The route that opens and closes the active session (docs/specs/
/// 2026-12-05-session-ready-and-motion.md §5 "Enter" and "Leave").
///
/// **Enter** (`AppMotion.enter`, `AppMotion.weight`): the session's iron
/// ground grows from [origin], the global rectangle of the button that was
/// pressed, to the full screen, its corners going from the button radius to
/// square. The page fades in over the last 60%. With no [origin] the ground
/// rises from the bottom edge. The ground is painted under the page, so the
/// first frame is iron even before the page has drawn anything.
///
/// **Leave** (`AppMotion.exit`, `AppMotion.drain`): the session is clipped
/// away downward, its top edge falling like a draining level, showing the
/// screen behind.
///
/// Under reduced motion (`MediaQuery.disableAnimationsOf`) both are a cut.
/// Every other push keeps `glassRoute`.
PageRoute<T> sessionRoute<T>(Widget page, {Rect? origin}) =>
    SessionRoute<T>(page: page, origin: origin);

/// The global rectangle of the widget that owns [context], for
/// [sessionRoute]'s `origin`; null when it is not laid out.
Rect? globalRectOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// See [sessionRoute].
class SessionRoute<T> extends PageRoute<T> {
  SessionRoute({required this.page, this.origin, super.settings});

  /// The session screen.
  final Widget page;

  /// Where the ground grows from, in global coordinates; null rises from
  /// the bottom edge.
  final Rect? origin;

  bool _reduced = false;

  /// Whether the navigator's `MediaQuery` asks for reduced motion. Read
  /// without registering a dependency: routes are not rebuilt by it.
  bool _readReduced() {
    final context = navigator?.context;
    if (context == null) return false;
    return context
            .getInheritedWidgetOfExactType<MediaQuery>()
            ?.data
            .disableAnimations ??
        false;
  }

  @override
  Duration get transitionDuration => _reduced ? Duration.zero : AppMotion.enter;

  @override
  Duration get reverseTransitionDuration =>
      _reduced ? Duration.zero : AppMotion.exit;

  @override
  void install() {
    _reduced = _readReduced();
    super.install();
  }

  @override
  bool didPop(T? result) {
    // The system setting may have changed while the session was open.
    _reduced = _readReduced();
    controller?.reverseDuration = reverseTransitionDuration;
    return super.didPop(result);
  }

  @override
  bool get opaque => true;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => page;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_reduced || AppMotion.reduced(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        if (t >= 1) return child!;
        final leaving = animation.status == AnimationStatus.reverse;
        return ClipRRect(
          clipper: _SessionClip(
            leaving: leaving,
            t: t,
            origin: origin,
            originRadius: AppRadius.button,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: AppColors.session.background),
              Opacity(
                opacity: leaving ? 1 : _contentFade.transform(t),
                child: child,
              ),
            ],
          ),
        );
      },
    );
  }

  /// The page fades in over the last 60% of the enter.
  static const _contentFade = Interval(0.4, 1, curve: AppMotion.weight);
}

/// The shape the session is clipped to at progress [t].
class _SessionClip extends CustomClipper<RRect> {
  const _SessionClip({
    required this.leaving,
    required this.t,
    required this.origin,
    required this.originRadius,
  });

  final bool leaving;

  /// The route animation's value: 0 closed, 1 full screen.
  final double t;
  final Rect? origin;
  final double originRadius;

  @override
  RRect getClip(Size size) {
    final full = Offset.zero & size;
    if (leaving) {
      // Time runs 1 → 0; the top edge falls slowly, then fast.
      final fallen = AppMotion.drain.transform(1 - t);
      return RRect.fromRectAndRadius(
        Rect.fromLTRB(0, size.height * fallen, size.width, size.height),
        Radius.zero,
      );
    }
    final p = AppMotion.weight.transform(t);
    final start =
        origin ??
        Rect.fromLTRB(0, size.height, size.width, size.height); // bottom edge
    final rect = Rect.lerp(start, full, p)!;
    final radius = origin == null ? 0.0 : lerpDouble(originRadius, 0, p)!;
    return RRect.fromRectAndRadius(rect, Radius.circular(radius));
  }

  @override
  bool shouldReclip(_SessionClip old) =>
      old.leaving != leaving ||
      old.t != t ||
      old.origin != origin ||
      old.originRadius != originRadius;
}
