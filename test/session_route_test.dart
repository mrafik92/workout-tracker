import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/session_route.dart';

/// The route into and out of the active session (spec 2026-12-05 §5
/// "Enter" and "Leave", plan ticket R4).
void main() {
  const screen = Size(800, 600);
  final navKey = GlobalKey<NavigatorState>();

  Future<void> pumpHome(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      navigatorKey: navKey,
      home: const Scaffold(body: Text('home')),
    ),
  );

  void push(Rect? origin) => navKey.currentState!.push(
    sessionRoute<void>(
      const Scaffold(body: Center(child: Text('session'))),
      origin: origin,
    ),
  );

  /// The route's clip around the session page, or null when it shows
  /// unclipped.
  RRect? sessionClip(WidgetTester tester) {
    final clips = find.ancestor(
      of: find.text('session'),
      matching: find.byType(ClipRRect),
    );
    if (clips.evaluate().isEmpty) return null;
    final clip = tester.widget<ClipRRect>(clips.first);
    return clip.clipper!.getClip(screen);
  }

  /// The hero controller builds a pushed page offstage, at its end state,
  /// for one frame; the next frame is the first one on screen.
  Future<void> pumpFirstVisibleFrame(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  bool groundPainted(WidgetTester tester) => find
      .byWidgetPredicate(
        (w) => w is ColoredBox && w.color == AppColors.session.background,
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('enter grows from the origin, leave falls from the top', (
    tester,
  ) async {
    await pumpHome(tester);
    const origin = Rect.fromLTWH(100, 400, 200, 56);
    push(origin);

    // First frame: the iron ground fills the button's rectangle with the
    // button's corners.
    await pumpFirstVisibleFrame(tester);
    final first = sessionClip(tester)!;
    expect(first.outerRect, origin);
    expect(first.tlRadiusX, AppRadius.button);
    expect(groundPainted(tester), isTrue);

    // Halfway: between the button and the screen, still rounded.
    await tester.pump(AppMotion.enter ~/ 2);
    final mid = sessionClip(tester)!;
    expect(mid.left, inExclusiveRange(0, origin.left));
    expect(mid.top, inExclusiveRange(0, origin.top));
    expect(mid.width, inExclusiveRange(origin.width, screen.width));
    expect(mid.tlRadiusX, inExclusiveRange(0, AppRadius.button));

    // Arrived: full screen, no clip, the screen behind is not painted.
    await tester.pumpAndSettle();
    expect(sessionClip(tester), isNull);
    expect(find.text('home'), findsNothing);
    expect(find.text('session'), findsOneWidget);

    // Leave: the top edge falls, the bottom stays, home shows behind.
    navKey.currentState!.pop();
    await tester.pump();
    await tester.pump(AppMotion.exit ~/ 2);
    final leaving = sessionClip(tester)!;
    expect(leaving.top, inExclusiveRange(0, screen.height));
    expect(leaving.bottom, screen.height);
    expect(leaving.left, 0);
    expect(leaving.right, screen.width);
    expect(find.text('home'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('session'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the leave falls slowly first (drain)', (tester) async {
    await pumpHome(tester);
    push(null);
    await tester.pumpAndSettle();

    navKey.currentState!.pop();
    await tester.pump();
    await tester.pump(AppMotion.exit ~/ 4);
    final quarter = sessionClip(tester)!.top;
    await tester.pump(AppMotion.exit ~/ 4);
    final half = sessionClip(tester)!.top;
    expect(quarter, lessThan(half - quarter));
    await tester.pumpAndSettle();
    expect(find.text('session'), findsNothing);
  });

  testWidgets('without an origin the ground rises from the bottom edge', (
    tester,
  ) async {
    await pumpHome(tester);
    push(null);

    await pumpFirstVisibleFrame(tester);
    final first = sessionClip(tester)!;
    expect(first.top, screen.height);
    expect(groundPainted(tester), isTrue);

    await tester.pump(AppMotion.enter ~/ 2);
    final mid = sessionClip(tester)!;
    expect(mid.top, inExclusiveRange(0, screen.height));
    expect(mid.bottom, screen.height);
    expect(mid.left, 0);
    expect(mid.right, screen.width);
    expect(mid.tlRadiusX, 0);

    await tester.pumpAndSettle();
    expect(sessionClip(tester), isNull);
    expect(find.text('session'), findsOneWidget);

    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('session'), findsNothing);
  });

  testWidgets('reduced motion: push and pop are cuts', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await pumpHome(tester);
    push(const Rect.fromLTWH(100, 400, 200, 56));

    // One frame: the session is there in full, unclipped, with nothing
    // left to animate.
    await tester.pump();
    expect(sessionClip(tester), isNull);
    expect(find.text('session'), findsOneWidget);
    expect(find.text('home'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    navKey.currentState!.pop();
    await tester.pump();
    expect(find.text('session'), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('globalRectOf returns the laid-out rectangle', (tester) async {
    late BuildContext boxContext;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 10, top: 20),
            child: Builder(
              builder: (context) {
                boxContext = context;
                return const SizedBox(width: 30, height: 40);
              },
            ),
          ),
        ),
      ),
    );
    expect(globalRectOf(boxContext), const Rect.fromLTWH(10, 20, 30, 40));
  });
}
