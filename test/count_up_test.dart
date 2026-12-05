import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// CountUp (motion spec §5 "Finish"): counts from zero to its value once,
/// ends on exactly the formatted value, and is a cut under reduced motion.
void main() {
  String clock(num v) {
    final s = v.round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  String tonnes(num v) => '${v.toStringAsFixed(1)} t';

  Future<void> pump(
    WidgetTester tester, {
    num value = 52 * 60 + 40,
    String Function(num)? format,
    bool reduce = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: CountUp(value: value, format: format ?? clock),
      ),
    ),
  );

  String shown(WidgetTester tester) =>
      tester.widget<Text>(find.byType(Text)).data!;

  testWidgets('starts at zero and ends on exactly the value', (tester) async {
    await pump(tester);
    expect(shown(tester), '0:00');
    await tester.pump(AppMotion.count ~/ 2);
    final middle = shown(tester);
    expect(middle, isNot('0:00'));
    expect(middle, isNot('52:40'));
    await tester.pumpAndSettle();
    expect(shown(tester), '52:40');
  });

  testWidgets('formats through the callback ("4.9 t", "15")', (tester) async {
    await pump(tester, value: 4.9, format: tonnes);
    await tester.pumpAndSettle();
    expect(find.text('4.9 t'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, value: 15, format: (v) => '${v.round()}');
    await tester.pumpAndSettle();
    expect(find.text('15'), findsOneWidget);
  });

  testWidgets('it counts once: a new value shows at once', (tester) async {
    await pump(tester, value: 15, format: (v) => '${v.round()}');
    await tester.pumpAndSettle();
    await pump(tester, value: 16, format: (v) => '${v.round()}');
    expect(find.text('16'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('screen readers hear the end value only', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(find.bySemanticsLabel('52:40'), findsOneWidget);
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('reduced motion: the end value from the first frame', (
    tester,
  ) async {
    await pump(tester, reduce: true);
    expect(shown(tester), '52:40');
    expect(tester.hasRunningAnimations, isFalse);
  });
}
