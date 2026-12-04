import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/settings/exercise_library_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

/// Regression for #23: closing the muscle picker put focus (and the
/// keyboard) back on the exercise sheet's Name field.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: const ExerciseLibraryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmounts the screen so drift's stream-close timers run inside the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  bool nameFocused(WidgetTester tester) {
    final field = find.descendant(
      of: find.widgetWithText(LabeledField, 'Name'),
      matching: find.byType(EditableText),
    );
    return tester.widget<EditableText>(field).focusNode.hasFocus;
  }

  for (final close in ['Done', 'system back']) {
    testWidgets('closing the muscle picker with $close leaves Name unfocused', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.widgetWithText(PrimaryButton, 'New exercise'));
      await tester.pumpAndSettle();
      // A new exercise starts with the Name field focused.
      expect(nameFocused(tester), isTrue);

      await tester.tap(find.widgetWithText(SecondaryButton, 'Assign muscles'));
      await tester.pumpAndSettle();
      if (close == 'Done') {
        await tester.tap(find.text('Chest').first);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();

      expect(find.text('New exercise'), findsWidgets);
      expect(nameFocused(tester), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);

      // Tapping the field still focuses it.
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(LabeledField, 'Name'),
          matching: find.byType(EditableText),
        ),
      );
      await tester.pumpAndSettle();
      expect(nameFocused(tester), isTrue);
      await unmount(tester);
    });
  }
}
