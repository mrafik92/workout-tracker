import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// The large-title header scrolls away entirely; the screen's primary
/// button (a [MorphingAction]) flies into a top bar as a compact pill when
/// it scrolls up to the top, and back when scrolled down.
void main() {
  Widget host({required bool withAction, required VoidCallback onStart}) {
    return MaterialApp(
      theme: AppThemeData.dark(),
      home: Scaffold(
        body: LargeTitleScrollView(
          title: 'Train',
          meta: 'Saturday, 5 December',
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              sliver: SliverList.list(
                children: [
                  AppCard.hero(
                    child: withAction
                        ? MorphingAction(
                            label: 'Start workout',
                            compactLabel: 'Start',
                            barTitle: 'Pull Day A',
                            onPressed: onStart,
                            child: PrimaryButton(
                              label: 'Start workout',
                              onPressed: onStart,
                            ),
                          )
                        : PrimaryButton(
                            label: 'Start workout',
                            onPressed: onStart,
                          ),
                  ),
                  for (var i = 0; i < 30; i++) ...[
                    const SizedBox(height: AppSpace.cardGap),
                    AppCard(child: Text('Card $i')),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  testWidgets('the start button morphs into the bar and back', (tester) async {
    var started = 0;
    await tester.pumpWidget(host(withAction: true, onStart: () => started++));
    await tester.pumpAndSettle();

    expect(find.text('Train'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Pull Day A'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();

    // The pill sits in the bar at the top, with the workout beside it.
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Pull Day A'), findsOneWidget);
    expect(tester.getRect(find.text('Start')).bottom, lessThan(80));

    await tester.tap(find.text('Start'));
    expect(started, 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsNothing);
    expect(find.text('Pull Day A'), findsNothing);

    // The button in the card works again.
    await tester.tap(find.text('Start workout'));
    expect(started, 2);
  });

  testWidgets('a half-way morph snaps to the nearer end', (tester) async {
    await tester.pumpWidget(host(withAction: true, onStart: () {}));
    await tester.pumpAndSettle();

    final button = tester.getRect(find.text('Start workout'));
    // Scroll until the button's top is a third of the way into the morph.
    final toStart = button.top - LargeTitleScrollView.barHeight;
    await tester.drag(
      find.byType(CustomScrollView),
      Offset(0, -(toStart + LargeTitleScrollView.morphTravel * 0.7)),
      touchSlopY: 0,
    );
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
    expect(tester.getRect(find.text('Start')).bottom, lessThan(80));
  });

  testWidgets('without an action, nothing stays at the top', (tester) async {
    await tester.pumpWidget(host(withAction: false, onStart: () {}));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Train'), findsNothing);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Pull Day A'), findsNothing);
  });

  testWidgets('an avatar flies to the top right and back', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeData.dark(),
        home: Scaffold(
          body: LargeTitleScrollView(
            title: 'Hub',
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(AppSpace.gutter),
                sliver: SliverList.list(
                  children: [
                    AppCard.rows(
                      children: [
                        ListRow(
                          leading: MorphingAction.avatar(
                            label: 'Profile',
                            onPressed: () => opened++,
                            child: const IconTile(
                              icon: Icons.person_rounded,
                              circle: true,
                            ),
                          ),
                          title: 'Sam',
                          onTap: () {},
                        ),
                      ],
                    ),
                    for (var i = 0; i < 30; i++) ...[
                      const SizedBox(height: AppSpace.cardGap),
                      AppCard(child: Text('Card $i')),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rest = tester.getRect(find.byIcon(Icons.person_rounded));
    expect(rest.left, lessThan(100));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();

    // In the bar: top right, beside the screen's title.
    final avatar = find.byIcon(Icons.person_rounded);
    expect(avatar, findsOneWidget);
    final docked = tester.getRect(avatar);
    expect(docked.top, lessThan(LargeTitleScrollView.barHeight));
    expect(docked.right, greaterThan(800 - AppSpace.gutter - 40));
    expect(find.text('Hub'), findsOneWidget);
    expect(find.bySemanticsLabel('Profile'), findsOneWidget);

    await tester.tap(avatar);
    expect(opened, 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byIcon(Icons.person_rounded)), rest);
  });

  group('tab view', () {
    Widget tabHost() {
      List<Widget> page(String name, int rows) => [
        SliverList.list(
          children: [
            for (var i = 0; i < rows; i++)
              SizedBox(height: 60, child: Text('$name $i')),
          ],
        ),
      ];
      return MaterialApp(
        theme: AppThemeData.dark(),
        home: Scaffold(
          body: LargeTitleTabView(
            title: 'Progress',
            tabs: const [
              AppTabItem('Long', icon: Icons.flag_outlined),
              AppTabItem('Short', icon: Icons.balance_outlined),
            ],
            pages: [page('Long', 40), page('Short', 2)],
          ),
        ),
      );
    }

    testWidgets('the tabs stick at the top under the title', (tester) async {
      // A status bar taller than the title gap, as on Android.
      tester.view.padding = FakeViewPadding(
        top: 42 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(tabHost());
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('Progress'));
      final rest = tester.getRect(find.byType(IconTabBar));
      // A set gap between the title and the tabs, whatever the status bar.
      expect(rest.top - title.bottom, moreOrLessEquals(AppSpace.lg));

      await tester.drag(find.text('Long 0'), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.text('Progress'), findsNothing);
      final stuck = tester.getRect(find.byType(IconTabBar));
      expect(stuck.top, lessThan(rest.top));
      // Right under the status bar.
      expect(stuck.top, moreOrLessEquals(42));
      expect(tester.takeException(), isNull);
    });

    testWidgets('swiping or tapping a tab changes the page', (tester) async {
      await tester.pumpWidget(tabHost());
      await tester.pumpAndSettle();
      expect(find.text('Long 0'), findsOneWidget);

      await tester.fling(find.byType(TabBarView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Short 0'), findsOneWidget);
      expect(find.text('Long 0'), findsNothing);

      await tester.tap(find.byTooltip('Long'));
      await tester.pumpAndSettle();
      expect(find.text('Long 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
