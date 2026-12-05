import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/hold_view.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

void main() {
  const sizes = [Size(390, 844), Size(360, 640)];

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    required double level,
    Widget? sets,
    VoidCallback? onStop,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: Scaffold(
          body: StateFlood(
            flood: FloodColors.hold,
            level: AlwaysStoppedAnimation(level),
            child: HoldView(
              figure: const ColoredBox(
                key: ValueKey('figure'),
                color: Color(0x00000000),
              ),
              name: 'Plank',
              subtitle: 'Set 2 of 3 · hold',
              elapsed: '0:27',
              targetLine: 'Target 0:45 · best 0:52',
              sets: sets,
              onStop: onStop ?? () {},
            ),
          ),
        ),
      ),
    );
  }

  Color textColor(WidgetTester tester, String text, {required bool flood}) {
    final texts = tester.widgetList<Text>(find.text(text)).toList();
    expect(texts, hasLength(2), reason: 'both StateFlood copies build $text');
    return (flood ? texts.last : texts.first).style!.color!;
  }

  // Both copies lay out the same, so tap where they sit and let the hit land
  // on whichever copy is on top (as on a device).
  Future<void> tapCopy(WidgetTester tester, Finder finder) =>
      tester.tapAt(tester.getCenter(finder.first));

  for (final size in sizes) {
    for (final level in [0.0, 1.0]) {
      testWidgets('lays out without overflow at ${size.width.toInt()}×'
          '${size.height.toInt()}, level $level, with set chips', (
        tester,
      ) async {
        await pump(
          tester,
          size: size,
          level: level,
          sets: const SizedBox(
            key: ValueKey('sets'),
            height: 56,
            child: Placeholder(),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Plank'), findsNWidgets(2));
        expect(find.text('Set 2 of 3 · hold'), findsNWidgets(2));
        expect(find.text('0:27'), findsNWidgets(2));
        expect(find.text('Target 0:45 · best 0:52'), findsNWidgets(2));
        expect(find.byKey(const ValueKey('sets')), findsNWidgets(2));
        expect(find.byKey(const ValueKey('figure')), findsNWidgets(2));
        expect(find.text('Stop'), findsNWidgets(2));
        expect(
          tester.getSize(find.byKey(const ValueKey('figure')).first).width,
          HoldView.figureSize,
        );
      });
    }
  }

  testWidgets('text is chalk on iron and chalk on the green flood', (
    tester,
  ) async {
    await pump(tester, size: const Size(390, 844), level: 0.5);
    expect(textColor(tester, '0:27', flood: false), FloodColors.ground.text);
    expect(textColor(tester, '0:27', flood: true), FloodColors.hold.text);
    expect(
      textColor(tester, 'Target 0:45 · best 0:52', flood: true),
      FloodColors.hold.muted,
    );
    expect(textColor(tester, 'Stop', flood: true), FloodColors.hold.onPrimary);
  });

  for (final level in [0.0, 0.5, 1.0]) {
    testWidgets('Stop and a tap anywhere call onStop at level $level', (
      tester,
    ) async {
      var stops = 0;
      await pump(
        tester,
        size: const Size(360, 640),
        level: level,
        onStop: () => stops++,
      );
      await tapCopy(tester, find.text('Stop'));
      await tester.pump();
      expect(stops, 1);

      // The numeral, the title, and empty space all stop the hold.
      await tapCopy(tester, find.text('0:27'));
      await tapCopy(tester, find.text('Plank'));
      await tester.tapAt(const Offset(180, 10));
      await tester.tapAt(const Offset(5, 400));
      await tester.pump();
      expect(stops, 5);
    });
  }

  testWidgets('a screen reader sees Stop once', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, size: const Size(390, 844), level: 1);
    expect(find.bySemanticsLabel('Stop'), findsOneWidget);
    expect(find.bySemanticsLabel('0:27 held'), findsOneWidget);
    handle.dispose();
  });
}
