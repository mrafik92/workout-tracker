import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/settings/settings_screen.dart';
import 'package:workout_tracker/services/feature_flags.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// F0: feature flags live in SharedPreferences, are off by default, and are
/// switched in Hub → Labs.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer newContainer() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  group('featureFlagsProvider', () {
    test('every flag is off by default', () async {
      final container = newContainer();
      await container.read(featureFlagsProvider.notifier).ready;
      for (final feature in AppFeature.values) {
        expect(container.read(featureEnabledProvider(feature)), isFalse);
      }
    });

    test('the key is feature_flag_<name>', () {
      expect(AppFeature.fasting.prefsKey, 'feature_flag_fasting');
    });

    test('reads false while prefs load, then the saved value', () async {
      SharedPreferences.setMockInitialValues({'feature_flag_fasting': true});
      final container = newContainer();
      expect(
        container.read(featureEnabledProvider(AppFeature.fasting)),
        isFalse,
      );
      await container.read(featureFlagsProvider.notifier).ready;
      expect(
        container.read(featureEnabledProvider(AppFeature.fasting)),
        isTrue,
      );
    });

    test('toggling persists across a new ProviderContainer', () async {
      final first = newContainer();
      final notifier = first.read(featureFlagsProvider.notifier);
      await notifier.ready;
      await notifier.setEnabled(AppFeature.fasting, true);
      expect(first.read(featureEnabledProvider(AppFeature.fasting)), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('feature_flag_fasting'), isTrue);

      final second = newContainer();
      await second.read(featureFlagsProvider.notifier).ready;
      expect(second.read(featureEnabledProvider(AppFeature.fasting)), isTrue);

      await second
          .read(featureFlagsProvider.notifier)
          .toggle(AppFeature.fasting);
      final third = newContainer();
      await third.read(featureFlagsProvider.notifier).ready;
      expect(third.read(featureEnabledProvider(AppFeature.fasting)), isFalse);
    });

    test(
      'a value set before prefs finish loading is not overwritten',
      () async {
        SharedPreferences.setMockInitialValues({'feature_flag_fasting': true});
        final container = newContainer();
        final notifier = container.read(featureFlagsProvider.notifier);
        final write = notifier.setEnabled(AppFeature.fasting, false);
        await notifier.ready;
        await write;
        expect(
          container.read(featureEnabledProvider(AppFeature.fasting)),
          isFalse,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('feature_flag_fasting'), isFalse);
      },
    );

    test('featureEnabledProvider follows the notifier', () async {
      final container = newContainer();
      final seen = <bool>[];
      container.listen(
        featureEnabledProvider(AppFeature.fasting),
        (_, next) => seen.add(next),
      );
      await container.read(featureFlagsProvider.notifier).ready;
      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, true);
      await container.pump(); // Dependents rebuild on the next tick.
      await container
          .read(featureFlagsProvider.notifier)
          .setEnabled(AppFeature.fasting, false);
      await container.pump();
      expect(seen, [true, false]);
    });
  });

  group('Hub → Labs', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    for (final (name, theme) in [
      ('dark', AppThemeData.dark()),
      ('light', AppThemeData.light()),
    ]) {
      testWidgets('shows a switch per flag and toggles it ($name)', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.75;
        addTearDown(tester.view.reset);
        final container = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(theme: theme, home: const SettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        const feature = AppFeature.fasting;
        final row = find.widgetWithText(ListRow, feature.label);
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();

        expect(find.text('LABS'), findsOneWidget);
        expect(find.text(feature.description), findsOneWidget);
        final switchFinder = find.byKey(
          ValueKey('labs-switch-${feature.name}'),
        );
        expect(tester.widget<Switch>(switchFinder).value, isFalse);

        // The switch turns it on and saves it.
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(container.read(featureEnabledProvider(feature)), isTrue);
        expect(tester.widget<Switch>(switchFinder).value, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(feature.prefsKey), isTrue);

        // Tapping the row turns it back off. (With the flag on, Tracking
        // has a "Fasting" row too, so tap the Labs row by its subtitle.)
        await tester.tap(find.text(feature.description));
        await tester.pumpAndSettle();
        expect(container.read(featureEnabledProvider(feature)), isFalse);
        expect(tester.widget<Switch>(switchFinder).value, isFalse);
        expect(prefs.getBool(feature.prefsKey), isFalse);

        // Unmount so drift's stream-close timers run inside the test.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
    }
  });
}
