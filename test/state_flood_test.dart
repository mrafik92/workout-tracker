import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Reads the [SessionInk] it is built under and shows its text colour, so a
/// test can tell the two copies apart.
class _Probe extends StatelessWidget {
  const _Probe({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    return Column(
      children: [
        Text(
          'Rest',
          key: ValueKey(ink.onFlood ? 'flood-text' : 'ground-text'),
          style: TextStyle(color: ink.text),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

void main() {
  Future<void> pumpFlood(
    WidgetTester tester, {
    required FloodColors? flood,
    required double level,
    VoidCallback? onTap,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.session(),
        home: StateFlood(
          flood: flood,
          level: AlwaysStoppedAnimation(level),
          child: _Probe(onTap: onTap),
        ),
      ),
    );
  }

  Color textColor(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey(key))).style!.color!;

  Rect floodClip(WidgetTester tester) {
    final clip = tester.renderObject<RenderClipRect>(find.byType(ClipRect));
    return clip.clipper!.getClip(clip.size);
  }

  for (final level in [0.0, 0.5, 1.0]) {
    testWidgets('at level $level both copies are built with their own ink', (
      tester,
    ) async {
      await pumpFlood(tester, flood: FloodColors.best, level: level);

      expect(find.byKey(const ValueKey('ground-text')), findsOneWidget);
      expect(find.byKey(const ValueKey('flood-text')), findsOneWidget);
      // Chalk on the iron ground, iron on the yellow flood.
      expect(textColor(tester, 'ground-text'), FloodColors.ground.text);
      expect(textColor(tester, 'flood-text'), FloodColors.best.text);
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == FloodColors.best.flood,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == FloodColors.ground.flood,
        ),
        findsOneWidget,
      );

      // The flood covers the bottom [level] of the area.
      final clip = floodClip(tester);
      expect(clip.bottom, 844);
      expect(clip.height, closeTo(844 * level, 0.01));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each copy hands the full flood set to its ink', (tester) async {
    await pumpFlood(tester, flood: FloodColors.rest, level: 0.5);
    final inks = tester
        .widgetList<SessionInk>(find.byType(SessionInk))
        .toList();
    expect(inks, hasLength(2));
    expect(inks.first.colors, FloodColors.ground);
    expect(inks.first.onFlood, isFalse);
    expect(inks.last.colors, FloodColors.rest);
    expect(inks.last.onFlood, isTrue);
    expect(inks.last.inset, FloodColors.rest.inset);
    expect(inks.last.primary, FloodColors.rest.primary);
  });

  testWidgets('without a flood only the ground is built', (tester) async {
    await pumpFlood(tester, flood: null, level: 1);
    expect(find.byKey(const ValueKey('ground-text')), findsOneWidget);
    expect(find.byKey(const ValueKey('flood-text')), findsNothing);
    expect(find.byType(ClipRect), findsNothing);
  });

  testWidgets('the flood copy is out of the semantics tree', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFlood(tester, flood: FloodColors.hold, level: 0.5);
    expect(find.bySemanticsLabel('Rest'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a tap lands once, on whichever copy shows there', (
    tester,
  ) async {
    var taps = 0;
    await pumpFlood(
      tester,
      flood: FloodColors.setUp,
      level: 0.5,
      onTap: () => taps++,
    );
    await tester.tapAt(const Offset(195, 800)); // under the level
    await tester.tapAt(const Offset(195, 200)); // above it
    expect(taps, 2);
  });

  testWidgets('the clip follows the level without a rebuild', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final level = ValueNotifier(1.0);
    addTearDown(level.dispose);
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StateFlood(
          flood: FloodColors.rest,
          level: level,
          child: Builder(
            builder: (context) {
              builds++;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    expect(builds, 2);
    expect(floodClip(tester).height, 844);

    level.value = 0.25;
    await tester.pump();
    expect(floodClip(tester).height, closeTo(211, 0.01));
    expect(builds, 2);

    level.value = 1.5; // clamped
    await tester.pump();
    expect(floodClip(tester).height, 844);
  });

  testWidgets('SessionInk falls back to the iron ground', (tester) async {
    late SessionInk ink;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          ink = SessionInk.of(context);
          return const SizedBox();
        },
      ),
    );
    expect(ink.colors, FloodColors.ground);
    expect(ink.onFlood, isFalse);
  });

  testWidgets('every theme serves the floods through context.floods', (
    tester,
  ) async {
    late SessionFloods floods;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.light(),
        home: Builder(
          builder: (context) {
            floods = context.floods;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(floods.rest, FloodColors.rest);
    expect(floods.best, FloodColors.best);
    expect(floods.setUp, FloodColors.setUp);
    expect(floods.hold, FloodColors.hold);
    expect(floods.ground, FloodColors.ground);
  });

  test('session numerals are Barlow Condensed 700 with tabular figures', () {
    final type = AppTypography.from(AppColors.session);
    final sizes = {
      type.sessionTimer: (190.0, 0.9),
      type.sessionSetUp: (170.0, 0.9),
      type.sessionValue: (116.0, 0.9),
      type.sessionStat: (56.0, 1.0),
      type.sessionNext: (44.0, 1.0),
    };
    for (final MapEntry(key: style, value: (size, height)) in sizes.entries) {
      expect(style.fontFamily, AppTypography.numeralFamily);
      expect(style.fontWeight, FontWeight.w700);
      expect(style.fontSize, size);
      expect(style.height, height);
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
  });
}
