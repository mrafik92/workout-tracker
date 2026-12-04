import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/shell_providers.dart';
import '../widgets/tab_fade_through.dart';
import '../widgets/ui/ui.dart';
import 'home/home_screen.dart';
import 'records/personal_records_screen.dart';
import 'settings/settings_screen.dart';

/// The app shell: the three tab roots behind the floating [AppTabBar].
///
/// Tabs switch with a short fade-through ([TabFadeThrough]) and stay alive
/// once visited, so each keeps its scroll position.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key});

  static const List<Widget> _screens = [
    HomeScreen(),
    PersonalRecordsScreen(),
    SettingsScreen(),
  ];

  static const _tabs = [
    AppTabItem('Today'),
    AppTabItem('Progress'),
    AppTabItem('Hub'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedIndex = ref.watch(shellIndexProvider);

    return PopScope(
      canPop: selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(shellIndexProvider.notifier).state = 0;
        }
      },
      child: Scaffold(
        extendBody: true,
        body: TabFadeThrough(index: selectedIndex, children: _screens),
        bottomNavigationBar: AppTabBar(
          items: _tabs,
          selectedIndex: selectedIndex,
          onSelected: (index) =>
              ref.read(shellIndexProvider.notifier).state = index,
        ),
      ),
    );
  }
}
