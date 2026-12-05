import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared tab index — any widget can switch tabs by writing to this provider.
/// ShellScreen watches it instead of keeping its own _selectedIndex state.
final shellIndexProvider = StateProvider<int>((ref) => 0);

/// Progress's pages, in tab order.
abstract final class ProgressPage {
  static const goals = 0;
  static const bodyweightRatio = 1;
  static const allLifts = 2;
}

/// A request for Progress to show one of its pages; [serial] changes on
/// every request, so asking for the same page twice still moves it.
final progressPageRequestProvider = StateProvider<({int page, int serial})>(
  (ref) => (page: ProgressPage.goals, serial: 0),
);

/// Switches to the Progress tab on [page] (a [ProgressPage]).
void showProgressPage(WidgetRef ref, int page) {
  final serial = ref.read(progressPageRequestProvider).serial + 1;
  ref.read(progressPageRequestProvider.notifier).state = (
    page: page,
    serial: serial,
  );
  ref.read(shellIndexProvider.notifier).state = 1;
}
