import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// RollingNumeral (motion spec §5 "A value changes"): only the changed
/// digits roll, up for an increase and down for a decrease, and reduced
/// motion makes it a cut.
void main() {
  const style = TextStyle(fontSize: 40, height: 1);

  Future<void> pump(
    WidgetTester tester,
    String text, {
    bool reduce = false,
    RollDirection? direction,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RollingNumeral(text, style: style, direction: direction),
        ),
      ),
    ),
  );

  /// The single-character Text drawn in the roll for [char], or the
  /// still one when it is not rolling.
  Finder digit(String char) => find.byWidgetPredicate(
    (w) => w is Text && w.data == char,
    description: 'digit $char',
  );

  /// The vertical offset the digit [char] is drawn at.
  double translationOf(WidgetTester tester, String char) {
    final translation = find.ancestor(
      of: digit(char),
      matching: find.byType(FractionalTranslation),
    );
    if (translation.evaluate().isEmpty) return 0;
    return tester
        .widget<FractionalTranslation>(translation.first)
        .translation
        .dy;
  }

  testWidgets('at rest it is one plain Text with tabular figures', (
    tester,
  ) async {
    await pump(tester, '82.5');
    final text = tester.widget<Text>(find.text('82.5'));
    expect(
      text.style!.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
    expect(find.byType(FractionalTranslation), findsNothing);
  });

  testWidgets('a roll up: the new digit rises from below, the old leaves up', (
    tester,
  ) async {
    await pump(tester, '82.5');
    final restSize = tester.getSize(find.byType(RollingNumeral));
    await pump(tester, '85');
    await tester.pump(const Duration(milliseconds: 40));

    // "8" is unchanged: no translation. "5" came in from below (positive
    // dy), "2" leaves upwards (negative dy).
    expect(translationOf(tester, '8'), 0);
    expect(translationOf(tester, '5'), greaterThan(0));
    expect(translationOf(tester, '2'), lessThan(0));
    // The full value stays findable (and sizes the numeral) mid-roll.
    expect(find.text('85'), findsOneWidget);
    expect(tester.getSize(find.byType(RollingNumeral)).height, restSize.height);

    await tester.pumpAndSettle();
    expect(find.text('85'), findsOneWidget);
    expect(find.byType(FractionalTranslation), findsNothing);
  });

  testWidgets('a roll down: the new digit drops in from above', (tester) async {
    await pump(tester, '85');
    await pump(tester, '82.5');
    await tester.pump(const Duration(milliseconds: 40));
    // "2" replaces "5" in the units and comes from above; "8" stays.
    expect(translationOf(tester, '2'), lessThan(0));
    expect(translationOf(tester, '8'), 0);
    await tester.pumpAndSettle();
    expect(find.text('82.5'), findsOneWidget);
  });

  testWidgets('a digit that does not change does not move', (tester) async {
    await pump(tester, '18');
    await pump(tester, '19');
    await tester.pump(const Duration(milliseconds: 40));
    final one = find.byWidgetPredicate((w) => w is Text && w.data == '1');
    expect(one, findsOneWidget);
    expect(
      find.ancestor(of: one, matching: find.byType(FractionalTranslation)),
      findsNothing,
    );
    expect(translationOf(tester, '9'), greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('a carry brings in a new leading digit', (tester) async {
    await pump(tester, '9');
    await pump(tester, '10');
    await tester.pump(const Duration(milliseconds: 40));
    expect(translationOf(tester, '1'), greaterThan(0));
    expect(translationOf(tester, '0'), greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('times compare as seconds and the direction can be forced', (
    tester,
  ) async {
    expect(RollingNumeral.parse('1:05'), 65);
    expect(RollingNumeral.parse('82.5'), 82.5);
    expect(RollingNumeral.parse('kg'), isNull);

    await pump(tester, '0:50');
    await pump(tester, '1:05');
    await tester.pump(const Duration(milliseconds: 40));
    expect(translationOf(tester, '1'), greaterThan(0));
    await tester.pumpAndSettle();

    await pump(tester, '2:05', direction: RollDirection.down);
    await tester.pump(const Duration(milliseconds: 40));
    expect(translationOf(tester, '2'), lessThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('the roll lasts AppMotion.quick', (tester) async {
    await pump(tester, '8');
    await pump(tester, '9');
    await tester.pump(AppMotion.quick - const Duration(milliseconds: 10));
    expect(find.byType(FractionalTranslation), findsWidgets);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(FractionalTranslation), findsNothing);
  });

  testWidgets('reduced motion: the new value is a cut', (tester) async {
    await pump(tester, '82.5', reduce: true);
    await pump(tester, '85', reduce: true);
    expect(find.byType(FractionalTranslation), findsNothing);
    expect(find.text('85'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
