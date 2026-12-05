import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/screens/log/widgets/set_up_view.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

void main() {
  const sizes = [Size(390, 844), Size(360, 640)];

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    required double level,
    String? note = 'Bench at 30°, low rack',
    Widget? rirRow,
    ValueChanged<int>? onAdjust,
    VoidCallback? onReady,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: Scaffold(
          body: StateFlood(
            flood: FloodColors.setUp,
            level: AlwaysStoppedAnimation(level),
            child: SetUpView(
              figure: const ColoredBox(
                key: ValueKey('figure'),
                color: Color(0x00000000),
              ),
              name: 'Incline DB Bench Press',
              plan: '3 sets · 8–12 reps · target RIR 2',
              countdown: '0:45',
              load: '26 kg × 8',
              note: note,
              rirRow: rirRow,
              onAdjust: onAdjust ?? (_) {},
              onReady: onReady ?? () {},
            ),
          ),
        ),
      ),
    );
  }

  Color textColor(WidgetTester tester, String text, {required bool flood}) {
    final finder = find.text(text);
    final texts = tester.widgetList<Text>(finder).toList();
    expect(texts, hasLength(2), reason: 'both StateFlood copies build $text');
    // The flood copy is built after (on top of) the ground copy.
    return (flood ? texts.last : texts.first).style!.color!;
  }

  // Both copies lay out the same, so tap where they sit and let the hit land
  // on whichever copy is on top (as on a device).
  Future<void> tapCopy(WidgetTester tester, Finder finder) =>
      tester.tapAt(tester.getCenter(finder.first));

  for (final size in sizes) {
    for (final level in [0.0, 1.0]) {
      testWidgets('lays out without overflow at ${size.width.toInt()}×'
          '${size.height.toInt()}, level $level, with a RIR row', (
        tester,
      ) async {
        await pump(
          tester,
          size: size,
          level: level,
          rirRow: const SizedBox(
            key: ValueKey('rir'),
            height: 56,
            child: Placeholder(),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Incline DB Bench Press'), findsNWidgets(2));
        expect(find.text('0:45'), findsNWidgets(2));
        expect(find.text('Load for set 1'), findsNWidgets(2));
        expect(find.text('26 kg × 8'), findsNWidgets(2));
        expect(find.text('Bench at 30°, low rack'), findsNWidgets(2));
        expect(find.byKey(const ValueKey('rir')), findsNWidgets(2));
        expect(find.byKey(const ValueKey('figure')), findsNWidgets(2));
        expect(find.text("I'm ready"), findsNWidgets(2));
      });
    }
  }

  testWidgets('the figure and countdown reach full size on a tall screen', (
    tester,
  ) async {
    await pump(tester, size: const Size(390, 844), level: 0);
    final figure = tester.getSize(find.byKey(const ValueKey('figure')).first);
    expect(figure.width, SetUpView.figureSize);
  });

  testWidgets('the note is optional', (tester) async {
    await pump(tester, size: const Size(360, 640), level: 1, note: null);
    expect(tester.takeException(), isNull);
    expect(find.text('Your note'), findsNothing);
  });

  testWidgets('text is chalk on the ground and iron on the white flood', (
    tester,
  ) async {
    await pump(tester, size: const Size(390, 844), level: 0.5);
    expect(textColor(tester, '0:45', flood: false), FloodColors.ground.text);
    expect(textColor(tester, '0:45', flood: true), FloodColors.setUp.text);
    expect(
      textColor(tester, 'Load for set 1', flood: true),
      FloodColors.setUp.muted,
    );
    expect(
      textColor(tester, "I'm ready", flood: true),
      FloodColors.setUp.onPrimary,
    );
  });

  for (final level in [0.0, 1.0]) {
    testWidgets('−15, +15 and I\'m ready fire at level $level', (tester) async {
      final adjusts = <int>[];
      var ready = 0;
      await pump(
        tester,
        size: const Size(360, 640),
        level: level,
        onAdjust: adjusts.add,
        onReady: () => ready++,
      );
      await tapCopy(tester, find.text('−15'));
      await tapCopy(tester, find.text('+15'));
      await tapCopy(tester, find.text("I'm ready"));
      await tester.pump();
      expect(adjusts, [-15, 15]);
      expect(ready, 1);
    });
  }

  testWidgets('a screen reader sees each control once', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, size: const Size(390, 844), level: 1);
    expect(
      find.bySemanticsLabel('15 seconds less set-up time'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('15 seconds more set-up time'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel("I'm ready"), findsOneWidget);
    expect(find.bySemanticsLabel('0:45 of set-up time left'), findsOneWidget);
    handle.dispose();
  });
}
