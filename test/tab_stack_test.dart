import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/widgets/tab_stack.dart';

/// A tab that counts how often it was mounted and keeps a scroll position.
class _Tab extends StatefulWidget {
  const _Tab(this.label, this.mounts);
  final String label;
  final Map<String, int> mounts;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  @override
  void initState() {
    super.initState();
    widget.mounts.update(widget.label, (n) => n + 1, ifAbsent: () => 1);
  }

  @override
  Widget build(BuildContext context) => ListView(
    key: PageStorageKey(widget.label),
    children: [
      for (var i = 0; i < 60; i++)
        SizedBox(height: 50, child: Text('${widget.label} $i')),
    ],
  );
}

Widget _host(int index, Map<String, int> mounts) {
  return MaterialApp(
    home: TabStack(
      index: index,
      children: [
        _Tab('Today', mounts),
        _Tab('Progress', mounts),
        _Tab('Hub', mounts),
      ],
    ),
  );
}

void main() {
  testWidgets('builds a tab on first visit only and never remounts it', (
    tester,
  ) async {
    final mounts = <String, int>{};
    await tester.pumpWidget(_host(0, mounts));
    expect(mounts, {'Today': 1});

    for (final i in [1, 0, 1, 2, 0, 2, 1]) {
      await tester.pumpWidget(_host(i, mounts));
    }
    expect(mounts, {'Today': 1, 'Progress': 1, 'Hub': 1});
  });

  testWidgets('keeps the scroll position across a switch', (tester) async {
    final mounts = <String, int>{};
    await tester.pumpWidget(_host(0, mounts));
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final offset = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(offset, greaterThan(0));

    await tester.pumpWidget(_host(1, mounts));
    await tester.pumpWidget(_host(0, mounts));

    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      offset,
    );
  });

  testWidgets('switches instantly, with no animation', (tester) async {
    final mounts = <String, int>{};
    await tester.pumpWidget(_host(0, mounts));
    await tester.pumpWidget(_host(2, mounts));

    expect(find.text('Today 0'), findsNothing);
    expect(find.text('Hub 0'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
