import 'package:flutter/widgets.dart';

/// Shows one of [children] at a time, like an [IndexedStack], and fades
/// through when [index] changes: the old tab fades out quickly, then the new
/// tab fades in while scaling up slightly from [_kEnterScale].
///
/// Each child is built the first time it is shown and then kept alive, so a
/// tab keeps its scroll position and local state across switches. Hidden
/// tabs are offstage with tickers and hero animations off.
///
/// With reduced motion on (`MediaQuery.disableAnimations`), switches are
/// instant.
class TabFadeThrough extends StatefulWidget {
  const TabFadeThrough({
    super.key,
    required this.index,
    required this.children,
    this.duration = kTabFadeThroughDuration,
  });

  final int index;
  final List<Widget> children;
  final Duration duration;

  @override
  State<TabFadeThrough> createState() => _TabFadeThroughState();
}

/// Total length of a tab switch.
const kTabFadeThroughDuration = Duration(milliseconds: 250);

/// Share of the switch spent fading the old tab out. The new tab fades in
/// over the rest, so the two never cross-fade on top of each other.
const _kExitShare = 0.3;

/// Scale the entering tab starts from.
const _kEnterScale = 0.98;

class _TabFadeThroughState extends State<TabFadeThrough>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );

  late final Animation<double> _exitOpacity = Tween<double>(begin: 1, end: 0)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, _kExitShare, curve: Curves.easeIn),
        ),
      );

  late final Animation<double> _enter = CurvedAnimation(
    parent: _controller,
    curve: const Interval(_kExitShare, 1, curve: Curves.easeOutCubic),
  );

  late final Animation<double> _enterScale = Tween<double>(
    begin: _kEnterScale,
    end: 1,
  ).animate(_enter);

  /// Tabs that have been shown at least once (built and kept alive).
  late final Set<int> _built = {widget.index};

  /// The tab fading out, while a switch runs.
  int? _leaving;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && _leaving != null) {
        setState(() => _leaving = null);
      }
    });
  }

  @override
  void didUpdateWidget(TabFadeThrough oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (widget.index == oldWidget.index) return;
    _built.add(widget.index);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _leaving = null;
      _controller.value = 1;
      return;
    }
    // If a switch is still running, the tab that was coming in is the one
    // leaving now; the half-faded one before it just disappears.
    _leaving = oldWidget.index;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.index;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_built.contains(i)) _slot(i, current),
      ],
    );
  }

  /// Every tab gets the same wrapper chain whether it is current, leaving or
  /// hidden (only the animations passed in change), so a switch never
  /// remounts a tab.
  Widget _slot(int i, int current) {
    final isCurrent = i == current;
    final isLeaving = i == _leaving;
    final visible = isCurrent || isLeaving;
    return KeyedSubtree(
      key: ValueKey(i),
      child: Offstage(
        offstage: !visible,
        child: TickerMode(
          enabled: visible,
          child: HeroMode(
            enabled: visible,
            child: IgnorePointer(
              ignoring: !isCurrent,
              child: FadeTransition(
                opacity: isCurrent
                    ? _enter
                    : isLeaving
                    ? _exitOpacity
                    : kAlwaysCompleteAnimation,
                child: ScaleTransition(
                  scale: isCurrent ? _enterScale : kAlwaysCompleteAnimation,
                  child: widget.children[i],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
