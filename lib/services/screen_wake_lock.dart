import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while the active session is in the foreground
/// (session spec §5 "Screen stays on").
///
/// Read it through [screenWakeLockProvider] so widget tests can override it
/// with a fake. Both calls are safe to repeat and never throw.
abstract interface class ScreenWakeLock {
  /// Keeps the screen from dimming and locking.
  Future<void> enable();

  /// Lets the screen dim and lock again.
  Future<void> disable();
}

/// [ScreenWakeLock] backed by `wakelock_plus`. A platform error (no plugin
/// in a test, an unsupported platform, an activity that is going away) is
/// logged and swallowed: a screen that dims is never worth a crash.
class WakelockPlusScreenWakeLock implements ScreenWakeLock {
  const WakelockPlusScreenWakeLock();

  @override
  Future<void> enable() => _guard(WakelockPlus.enable, 'enable');

  @override
  Future<void> disable() => _guard(WakelockPlus.disable, 'disable');

  static Future<void> _guard(Future<void> Function() call, String what) async {
    try {
      await call();
    } catch (e) {
      debugPrint('ScreenWakeLock: $what failed: $e');
    }
  }
}

/// A [ScreenWakeLock] that does nothing but remember whether it is held.
/// For tests and previews.
class FakeScreenWakeLock implements ScreenWakeLock {
  /// Whether [enable] was called more recently than [disable].
  bool held = false;

  /// Every call in order: `true` for enable, `false` for disable.
  final List<bool> calls = [];

  @override
  Future<void> enable() async {
    held = true;
    calls.add(true);
  }

  @override
  Future<void> disable() async {
    held = false;
    calls.add(false);
  }
}

/// The app's [ScreenWakeLock]. Tests override it:
/// `screenWakeLockProvider.overrideWithValue(FakeScreenWakeLock())`.
final screenWakeLockProvider = Provider<ScreenWakeLock>(
  (ref) => const WakelockPlusScreenWakeLock(),
);
