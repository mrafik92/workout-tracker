import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/debug/ui_gallery_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/motion_figure.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The gallery's "Session motion" page (motion spec §6): every movement
/// that exists so far, each played again by its button, with and without
/// reduced motion.
void main() {
  /// A digit sliding in the digit-roll demo.
  final rolling = find.descendant(
    of: find.byType(RollingNumeral),
    matching: find.byType(FractionalTranslation),
  );

  Future<void> pumpPage(WidgetTester tester, {bool reduce = false}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    if (reduce) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: const SessionMotionPage(),
        ),
      ),
    );
  }

  testWidgets('the gallery links to the page', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppThemeData.light(),
          home: const UiGalleryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Session motion'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Session motion'));
    await tester.pump();
    await tester.tap(find.text('Session motion'));
    // The first figure on the page loops, so the page never settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SessionMotionPage), findsOneWidget);
  });

  testWidgets('every item plays and ends on its end state', (tester) async {
    await pumpPage(tester);
    await tester.pump();
    for (final item in SessionMotionPage.items) {
      expect(find.text(item.title), findsOneWidget);
    }
    // Count-up and the play-once figures run on open, and end.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('52:40'), findsOneWidget);
    expect(find.text('4.9 t'), findsOneWidget);

    // Digit roll: 82.5 → 85, rolling.
    expect(find.text('82.5'), findsOneWidget);
    await tester.tap(find.text('Next value'));
    await tester.pump(const Duration(milliseconds: 40));
    expect(rolling, findsWidgets);
    await tester.pump(AppMotion.quick);
    expect(find.text('85'), findsOneWidget);

    // Count again restarts from zero.
    await tester.ensureVisible(find.text('Count again'));
    await tester.tap(find.text('Count again'));
    await tester.pump();
    expect(find.text('0:00'), findsOneWidget);
    await tester.pump(AppMotion.count);
    expect(find.text('52:40'), findsOneWidget);

    await tester.ensureVisible(find.text('Play again'));
    await tester.tap(find.text('Play again'));
    await tester.pump();
    expect(find.byType(MotionFigure), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion: every item is a cut', (tester) async {
    await pumpPage(tester, reduce: true);
    await tester.pump();
    expect(find.text('52:40'), findsOneWidget);
    await tester.tap(find.text('Next value'));
    await tester.pump();
    expect(rolling, findsNothing);
    expect(find.text('85'), findsOneWidget);
    await tester.ensureVisible(find.text('Count again'));
    await tester.tap(find.text('Count again'));
    await tester.pump();
    expect(find.text('52:40'), findsOneWidget);
    // Every figure holds its still, the looping one included.
    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<MotionPainter>();
    expect(painters, hasLength(4));
    expect(painters.map((p) => p.animating()), everyElement(isFalse));
  });
}
