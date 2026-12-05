import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

void main() {
  /// A digit sliding inside the stepper's numeral.
  final rolling = find.descendant(
    of: find.byType(RollingNumeral),
    matching: find.byType(FractionalTranslation),
  );

  Future<void> pumpStepper(
    WidgetTester tester, {
    required String value,
    double width = 220,
    VoidCallback? onDecrement,
    VoidCallback? onIncrement,
    VoidCallback? onTapValue,
    Size screen = const Size(390, 844),
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: NumeralStepper(
                value: value,
                label: 'kg',
                valueSemantics: 'Weight $value kilograms, tap to type',
                decrementSemantics: 'Less weight',
                incrementSemantics: 'More weight',
                onDecrement: onDecrement,
                onIncrement: onIncrement,
                onTapValue: onTapValue,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('minus, plus and a tap on the numeral fire their callbacks', (
    tester,
  ) async {
    var down = 0, up = 0, keypad = 0;
    await pumpStepper(
      tester,
      value: '82.5',
      onDecrement: () => down++,
      onIncrement: () => up++,
      onTapValue: () => keypad++,
    );
    await tester.tap(find.bySemanticsLabel('More weight'));
    await tester.tap(find.bySemanticsLabel('More weight'));
    await tester.tap(find.bySemanticsLabel('Less weight'));
    await tester.tap(find.text('82.5'));
    expect((down, up, keypad), (1, 2, 1));
  });

  testWidgets('the buttons are 48 px targets', (tester) async {
    await pumpStepper(
      tester,
      value: '8',
      onDecrement: () {},
      onIncrement: () {},
    );
    for (final label in ['Less weight', 'More weight']) {
      expect(tester.getSize(find.bySemanticsLabel(label)), const Size(48, 48));
    }
  });

  testWidgets('a vertical drag steps: up adds, down takes away', (
    tester,
  ) async {
    var down = 0, up = 0;
    await pumpStepper(
      tester,
      value: '8',
      onDecrement: () => down++,
      onIncrement: () => up++,
    );
    final numeral = find.text('8');
    // 3 steps of 24 px up (plus slop), then 2 down.
    await tester.drag(numeral, const Offset(0, -80));
    expect(up, greaterThanOrEqualTo(2));
    final upAfter = up;
    await tester.drag(numeral, const Offset(0, 60));
    expect(down, greaterThanOrEqualTo(1));
    expect(up, upAfter);
  });

  testWidgets('a null callback disables that button', (tester) async {
    var up = 0;
    await pumpStepper(tester, value: '0', onIncrement: () => up++);
    await tester.tap(find.bySemanticsLabel('Less weight'));
    await tester.drag(find.text('0'), const Offset(0, 80));
    await tester.tap(find.bySemanticsLabel('More weight'));
    expect(up, 1);
  });

  testWidgets('a long numeral shrinks to fit a small phone', (tester) async {
    await pumpStepper(
      tester,
      value: '1002.5',
      width: 140,
      screen: const Size(360, 640),
      onDecrement: () {},
      onIncrement: () {},
    );
    expect(tester.takeException(), isNull);
    final numeral = tester.getRect(find.text('1002.5'));
    final stepper = tester.getRect(find.byType(NumeralStepper));
    expect(numeral.width, lessThanOrEqualTo(stepper.width + 0.01));
  });

  testWidgets('colours come from the ink it sits on', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: SessionInk(
          colors: FloodColors.best,
          onFlood: true,
          child: SizedBox(
            width: 200,
            child: NumeralStepper(
              value: '8',
              label: 'reps',
              onDecrement: () {},
              onIncrement: () {},
            ),
          ),
        ),
      ),
    );
    expect(
      tester.widget<Text>(find.text('8')).style!.color,
      FloodColors.best.text,
    );
    expect(
      tester.widget<Text>(find.text('reps')).style!.color,
      FloodColors.best.muted,
    );
    final fills = tester
        .widgetList<Material>(find.byType(Material))
        .where((m) => m.shape is CircleBorder)
        .map((m) => m.color);
    expect(fills, everyElement(FloodColors.best.inset));
  });

  testWidgets('a new value rolls its changed digits, without a size jump', (
    tester,
  ) async {
    await pumpStepper(tester, value: '82.5', onIncrement: () {});
    await pumpStepper(tester, value: '85', onIncrement: () {});
    await tester.pump(const Duration(milliseconds: 40));
    expect(rolling, findsWidgets);
    final during = tester.getSize(find.byType(NumeralStepper));
    await tester.pumpAndSettle();
    expect(rolling, findsNothing);
    // The numeral has the size of the new value from the roll's first frame.
    expect(tester.getSize(find.byType(NumeralStepper)), during);
    expect(find.text('85'), findsOneWidget);
  });

  testWidgets('reduced motion: a new value is a cut', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpStepper(tester, value: '82.5', onIncrement: () {});
    await pumpStepper(tester, value: '85', onIncrement: () {});
    expect(rolling, findsNothing);
    expect(find.text('85'), findsOneWidget);
  });
}
