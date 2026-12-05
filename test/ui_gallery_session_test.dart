import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/debug/ui_gallery_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The gallery's session entries: the four floods draining and the
/// numeral steppers, in the session theme.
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
}
