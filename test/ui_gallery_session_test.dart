import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/debug/ui_gallery_screen.dart';
import 'package:workout_tracker/screens/log/widgets/stage_motion.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The gallery's session entries: the four floods draining and the
/// numeral steppers, in the session theme; and the stage items of the
/// "Session motion" page (motion spec §5).
void main() {
  testWidgets('gallery shows the session floods and the numeral stepper', (
    tester,
  ) async {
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
    final list = find.byType(Scrollable).first;

    await tester.scrollUntilVisible(
      find.text('SESSION FLOODS'),
      400,
      scrollable: list,
    );
    await tester.scrollUntilVisible(
      find.text("I'm ready", skipOffstage: false).first,
      200,
      scrollable: list,
    );
    // Four floods, each built twice (ground and flood copy).
    expect(find.byType(StateFlood), findsNWidgets(4));
    expect(find.byType(SessionInk), findsNWidgets(8));

    await tester.scrollUntilVisible(find.text('82.5'), 200, scrollable: list);
    expect(find.byType(NumeralStepper), findsNWidgets(2));
    // Scroll the button itself into view: sections above it move it around.
    await tester.ensureVisible(find.bySemanticsLabel('More weight'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('More weight'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('85'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('session motion: stage items', () {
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
      await tester.pump();
    }

    /// The flood under [word] (each stage demo shows one word).
    StateFlood floodOf(WidgetTester tester, String word) => tester.widget(
      find
          .ancestor(of: find.text(word).first, matching: find.byType(StateFlood))
          .first,
    );

    double chalk(WidgetTester tester) =>
        tester.widget<RevealCurtain>(find.byType(RevealCurtain)).level.value;

    testWidgets('Start, flood rise and view fade play and end', (tester) async {
      await pumpPage(tester);
      for (final title in ['Start', 'Flood rise into Rest', 'View fade']) {
        expect(find.text(title), findsOneWidget);
      }

      // Start: Ready under rising chalk, then Lift as it drains.
      expect(find.text('Ready'), findsOneWidget);
      await tester.pump(AppMotion.rise ~/ 2);
      expect(chalk(tester), inExclusiveRange(0, 1));
      // The flood demo rises at the same time.
      final rest = floodOf(tester, 'Rest').level;
      expect(rest.value, inExclusiveRange(0, 1));
      await tester.pump(AppMotion.rise);
      await tester.pump();
      expect(find.text('Ready'), findsNothing);
      expect(find.text('Lift'), findsWidgets);
      expect(rest.value, closeTo(1, 0.05));
      await tester.pump(AppMotion.settle + AppMotion.quick);
      expect(chalk(tester), 0);

      // The 6 s rest is empty at 6 s.
      await tester.pump(const Duration(seconds: 6));
      expect(rest.value, 0);

      // View fade: both copies share one opacity.
      await tester.ensureVisible(find.text('Next stage'));
      await tester.tap(find.text('Next stage'));
      await tester.pump();
      await tester.pump(AppMotion.quick ~/ 2);
      // The fade demo's two copies (ground and flood) are the last two.
      final words = find.text('Rest').evaluate().toList();
      final fades = [
        for (final w in words.skip(words.length - 2))
          tester.widget<FadeTransition>(
            find
                .ancestor(
                  of: find.byWidget(w.widget),
                  matching: find.byType(FadeTransition),
                )
                .first,
          ),
      ];
      expect(fades, hasLength(2));
      expect(identical(fades[0].opacity, fades[1].opacity), isTrue);
      expect(fades.first.opacity.value, inExclusiveRange(0, 1));
      await tester.pump(AppMotion.quick);
      expect(fades.first.opacity.value, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion: the stage items cut', (tester) async {
      await pumpPage(tester, reduce: true);
      expect(find.text('Ready'), findsNothing);
      expect(find.text('Lift'), findsWidgets);
      expect(chalk(tester), 0);
      expect(floodOf(tester, 'Rest').level.value, 1);
      await tester.ensureVisible(find.text('Next stage'));
      await tester.tap(find.text('Next stage'));
      await tester.pump();
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.text('Rest').last,
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, 1);
    });
  });
}
