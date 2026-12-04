import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/services/screen_wake_lock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the real wake lock swallows platform errors', () async {
    // No plugin is registered in a test: every call fails underneath.
    const lock = WakelockPlusScreenWakeLock();
    await expectLater(lock.enable(), completes);
    await expectLater(lock.disable(), completes);
  });

  test('the provider defaults to wakelock_plus and can be overridden', () {
    final real = ProviderContainer();
    addTearDown(real.dispose);
    expect(
      real.read(screenWakeLockProvider),
      isA<WakelockPlusScreenWakeLock>(),
    );

    final fake = FakeScreenWakeLock();
    final container = ProviderContainer(
      overrides: [screenWakeLockProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    expect(container.read(screenWakeLockProvider), same(fake));
  });

  test('the fake records enable and disable', () async {
    final fake = FakeScreenWakeLock();
    await fake.enable();
    expect(fake.held, isTrue);
    await fake.disable();
    expect(fake.held, isFalse);
    expect(fake.calls, [true, false]);
  });
}
