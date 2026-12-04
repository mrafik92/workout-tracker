import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/shell_providers.dart';
import '../widgets/ui/ui.dart';
import 'home/home_screen.dart';
import 'records/personal_records_screen.dart';
import 'settings/settings_screen.dart';

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  int _prevIndex = 0;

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
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(shellIndexProvider);
    final goingForward = selectedIndex >= _prevIndex;

    return PopScope(
      canPop: selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(shellIndexProvider.notifier).state = 0;
        }
      },
      child: Scaffold(
        extendBody: true,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          transitionBuilder: (child, animation) => _PageFlipTransition(
            animation: animation,
            goingForward: goingForward,
            child: child,
          ),
          child: KeyedSubtree(
            key: ValueKey(selectedIndex),
            child: _screens[selectedIndex],
          ),
        ),
        bottomNavigationBar: AppTabBar(
          items: _tabs,
          selectedIndex: selectedIndex,
          onSelected: (index) {
            setState(() => _prevIndex = selectedIndex);
            ref.read(shellIndexProvider.notifier).state = index;
          },
        ),
      ),
    );
  }
}

// ─── Page flip transition ─────────────────────────────────────────────────────

class _PageFlipTransition extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  final bool goingForward;

  const _PageFlipTransition({
    required this.animation,
    required this.child,
    required this.goingForward,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (ctx, ch) {
        final t = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ).value;
        final angle = (1 - t) * (goingForward ? 0.35 : -0.35);
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0010)
          ..rotateY(angle);
        return Transform(
          transform: matrix,
          alignment: goingForward
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: ch),
        );
      },
      child: child,
    );
  }
}
