import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// A snack bar raised from a tab root (its own Scaffold, nested in the
/// shell's Scaffold that carries the floating [AppTabBar]) must sit above
/// the tab bar, never under it.
void main() {
  for (final light in [false, true]) {
    testWidgets('snack bar from a tab root clears the tab bar '
        '(${light ? 'light' : 'dark'})', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late BuildContext tabRoot;
      await tester.pumpWidget(
        MaterialApp(
          theme: light ? AppThemeData.light() : AppThemeData.dark(),
          home: Scaffold(
            extendBody: true,
            body: Scaffold(
              body: Builder(
                builder: (c) {
                  tabRoot = c;
                  return const SizedBox.expand();
                },
              ),
            ),
            bottomNavigationBar: AppTabBar(
              items: const [AppTabItem('Today'), AppTabItem('Hub')],
              selectedIndex: 0,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      ScaffoldMessenger.of(
        tabRoot,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
      await tester.pumpAndSettle();

      final snack = tester.getRect(find.byType(SnackBar));
      final pill = tester.getRect(find.text('Today'));
      expect(snack.bottom, lessThanOrEqualTo(pill.top));
      expect(snack.bottom, lessThanOrEqualTo(800 - AppSpace.xl));
    });
  }
}
