import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/widgets/tab_fade_through.dart';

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

Widget _host(int index, Map<String, int> mounts, {bool reduceMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: TabFadeThrough(
        index: index,
        children: [
          _Tab('Today', mounts),
          _Tab('Progress', mounts),
          _Tab('Hub', mounts),
        ],
      ),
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
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(0, mounts));
    await tester.pumpAndSettle();

    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      offset,
    );
  });

  testWidgets('fades through: out first, then in, done within 250 ms', (
    tester,
  ) async {
    final mounts = <String, int>{};
    await tester.pumpWidget(_host(0, mounts));
    await tester.pumpWidget(_host(1, mounts));

    double opacityOf(String text) {
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.text(text, skipOffstage: false),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      return fade.opacity.value;
    }

    // Early on, the old tab is still partly visible and the new one is not
    // shown yet: no cross-fade of two full pages.
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacityOf('Today 0'), inExclusiveRange(0, 1));
    expect(opacityOf('Progress 0'), 0);
    // The leaving tab can't be tapped.
    expect(
      tester
          .widget<IgnorePointer>(
            find
                .ancestor(
                  of: find
                      .ancestor(
                        of: find.text('Today 0'),
                        matching: find.byType(FadeTransition),
                      )
                      .first,
                  matching: find.byType(IgnorePointer),
                )
                .first,
          )
          .ignoring,
      isTrue,
    );

    await tester.pump(const Duration(milliseconds: 210));
    expect(opacityOf('Progress 0'), 1);
    expect(opacityOf('Today 0'), 0);
    // The faded-out tab goes offstage on the next frame.
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Today 0'), findsNothing, reason: 'old tab is offstage');
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('switches instantly with reduced motion', (tester) async {
    final mounts = <String, int>{};
    await tester.pumpWidget(_host(0, mounts, reduceMotion: true));
    await tester.pumpWidget(_host(2, mounts, reduceMotion: true));

    expect(find.text('Today 0'), findsNothing);
    expect(find.text('Hub 0'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
