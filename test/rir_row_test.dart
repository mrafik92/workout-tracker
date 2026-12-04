import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/rir_row.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/state_flood.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget row, {
  Size size = const Size(390, 844),
  FloodColors? flood,
  double level = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppThemeData.session(),
      home: StateFlood(
        flood: flood,
        level: AlwaysStoppedAnimation(level),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Center(child: row),
        ),
      ),
    ),
  );
}

void main() {
  test(
    'isSelected: whole values, 5 or more is 5+, half steps select nothing',
    () {
      expect(RirRow.isSelected(2, 2), isTrue);
      expect(RirRow.isSelected(2, null), isFalse);
      expect(RirRow.isSelected(5, 5), isTrue);
      expect(RirRow.isSelected(5, 6), isTrue);
      expect(RirRow.isSelected(4, 6), isFalse);
      for (var i = 0; i <= RirRow.maxValue; i++) {
        expect(RirRow.isSelected(i, 2.5), isFalse);
      }
    },
  );

  testWidgets('shows 0 to 5+, the title and the target', (tester) async {
    await _pump(tester, RirRow(value: null, target: 2, onSelected: (_) {}));
    for (final label in ['0', '1', '2', '3', '4', '5+']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Reps left in the tank?'), findsOneWidget);
    expect(find.text('Target 2'), findsOneWidget);
  });

  testWidgets('a half-step target keeps its half; no target hides the hint', (
    tester,
  ) async {
    await _pump(tester, RirRow(value: null, target: 1.5, onSelected: (_) {}));
    expect(find.text('Target 1.5'), findsOneWidget);
    await _pump(tester, RirRow(value: null, onSelected: (_) {}));
    expect(find.textContaining('Target'), findsNothing);
  });

  testWidgets('each button reports its value; 5+ reports 5', (tester) async {
    final picked = <int>[];
    await _pump(tester, RirRow(value: 1, onSelected: picked.add));
    for (final label in ['0', '1', '2', '3', '4', '5+']) {
      await tester.tap(find.text(label));
    }
    expect(picked, [0, 1, 2, 3, 4, 5]);
  });

  testWidgets('semantics: labels and the selected state', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, RirRow(value: 1, onSelected: (_) {}));
    expect(
      tester.getSemantics(find.bySemanticsLabel('1 rep left')),
      matchesSemantics(
        label: '1 rep left',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isEnabled: true,
        hasEnabledState: true,
        hasTapAction: true,
      ),
    );
    expect(find.bySemanticsLabel('0 reps left'), findsOneWidget);
    expect(find.bySemanticsLabel('5 or more reps left'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the selected button takes the primary pair of each ink', (
    tester,
  ) async {
    for (final flood in [FloodColors.rest, FloodColors.best]) {
      await _pump(
        tester,
        RirRow(value: 3, onSelected: (_) {}),
        flood: flood,
        level: 0.5,
      );
      final labels = tester
          .widgetList<Text>(find.text('3'))
          .map((t) => t.style!.color)
          .toList();
      expect(labels, [FloodColors.ground.onPrimary, flood.onPrimary]);
      final others = tester
          .widgetList<Text>(find.text('4'))
          .map((t) => t.style!.color)
          .toList();
      expect(others, [FloodColors.ground.text, flood.text]);
    }
  });

  testWidgets('null onSelected disables the row', (tester) async {
    await _pump(tester, const RirRow(value: null, onSelected: null));
    await tester.tap(find.text('2'));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets('fits at ${size.width.toInt()} wide under both inks', (
      tester,
    ) async {
      for (final level in [0.0, 1.0]) {
        await _pump(
          tester,
          RirRow(value: 5, target: 2, onSelected: (_) {}),
          size: size,
          flood: FloodColors.rest,
          level: level,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(RirRow), findsNWidgets(2));
      }
    });
  }
}
