import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/database_provider.dart';
import 'package:workout_tracker/screens/records/personal_records_screen.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// Progress is three pages under one large title, switched by icon tabs or
/// by swiping. Every page must build on an empty database.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('every Progress view builds under the large title', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppThemeData.dark(),
          home: const PersonalRecordsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('LIFT GOALS'), findsOneWidget);

    // Icon tabs: no text, a tooltip and a screen-reader label each.
    expect(find.byTooltip('Goals'), findsOneWidget);
    expect(find.bySemanticsLabel('BW ratio'), findsOneWidget);
    expect(find.byTooltip('Log'), findsNothing);

    await tester.tap(find.byTooltip('BW ratio'));
    await tester.pumpAndSettle();
    expect(find.text('No lifts pinned'), findsOneWidget);

    await tester.tap(find.byTooltip('All lifts'));
    await tester.pumpAndSettle();
    expect(find.text('No logged lifts yet'), findsOneWidget);

    // Swiping right goes back a page.
    await tester.fling(find.byType(TabBarView), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('No lifts pinned'), findsOneWidget);
    expect(find.text('No logged lifts yet'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await db.close();
  });
}
