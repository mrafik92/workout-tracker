import 'package:flutter/widgets.dart';

/// Shows one of [children] at a time and switches instantly, with no
/// transition.
///
/// Like an [IndexedStack], but each child is built the first time it is
/// shown, not up front. Once built, a tab stays alive and keeps its scroll
/// position and local state across switches. Hidden tabs are offstage with
/// tickers and hero animations off.
class TabStack extends StatefulWidget {
  const TabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<TabStack> {
  /// Tabs that have been shown at least once (built and kept alive).
  late final Set<int> _built = {widget.index};

  @override
  void didUpdateWidget(TabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _built.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_built.contains(i))
            KeyedSubtree(
              key: ValueKey(i),
              child: Offstage(
                offstage: i != widget.index,
                child: TickerMode(
                  enabled: i == widget.index,
                  child: HeroMode(
                    enabled: i == widget.index,
                    child: widget.children[i],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
