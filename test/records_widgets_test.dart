// Widget tests for the Progress tab's presentational widgets
// (lib/screens/records/widgets/): every goal-card state, the goal sheet's
// results, and the All lifts row's actions.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/database/daos/sessions_dao.dart';
import 'package:workout_tracker/database/daos/sets_dao.dart';
import 'package:workout_tracker/models/personal_record_entry.dart';
import 'package:workout_tracker/providers/session_providers.dart';
import 'package:workout_tracker/screens/records/widgets/lift_goal_card.dart';
import 'package:workout_tracker/screens/records/widgets/lift_goal_sheet.dart';
import 'package:workout_tracker/screens/records/widgets/lift_record_row.dart';
import 'package:workout_tracker/screens/records/widgets/session_log.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/ui.dart';

Widget _host(Widget child, {bool dark = true}) => MaterialApp(
  theme: dark ? AppThemeData.dark() : AppThemeData.light(),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

const _squat = PersonalRecordEntry(
  exerciseId: 1,
  exerciseName: 'Back Squat',
  exerciseCategory: 'Legs',
  isTimed: false,
  maxWeightKg: 100,
  estimatedOneRm: 126.7,
);

void main() {
  group('SessionLogRow', () {
    // Regression: the Log view showed "RIR 1.0" where History shows "RIR 1".
    for (final (avg, label) in [(1.0, 'RIR 1'), (1.5, 'RIR 1.5')]) {
      testWidgets('average effort reads $label', (tester) async {
        final session = WorkoutSession(
          syncId: 's',
          updatedAt: DateTime.utc(2026, 12, 1),
          id: 1,
          date: DateTime(2026, 12, 1),
          workoutName: 'Push Day A',
        );
        await tester.pumpWidget(
          _host(
            SessionLogRow(
              entry: SessionWithProgram(session: session),
              stats: SessionSetStats(
                sessionId: 1,
                totalVolume: 1000,
                setCount: 3,
                avgRir: avg,
                topWeight: 80,
                exerciseCount: 1,
                prCount: 0,
              ),
              onTap: () {},
            ),
          ),
        );
        expect(find.textContaining(label), findsOneWidget);
        expect(find.textContaining('RIR 1.0'), findsNothing);
      });
    }
  });

  group('LiftGoalCard', () {
    Future<void> pump(
      WidgetTester tester, {
      required ExerciseLiftGoal goal,
      PersonalRecordEntry? pr,
      VoidCallback? onEdit,
      VoidCallback? onOpen,
      bool dark = true,
    }) => tester.pumpWidget(
      _host(
        LiftGoalCard(
          exerciseName: 'Back Squat',
          primaryMuscle: 'Quads',
          goal: goal,
          pr: pr,
          onEditGoal: onEdit ?? () {},
          onOpenHistory: onOpen ?? () {},
        ),
        dark: dark,
      ),
    );

    testWidgets('in progress: estimate over target, percent, no badge', (
      tester,
    ) async {
      var edits = 0;
      var opens = 0;
      await pump(
        tester,
        goal: const ExerciseLiftGoal(exerciseId: 1, targetWeightKg: 120),
        pr: _squat,
        onEdit: () => edits++,
        onOpen: () => opens++,
      );
      expect(find.text('Back Squat'), findsOneWidget);
      expect(find.textContaining('108.5'), findsOneWidget);
      expect(find.text('Est. 5RM · 90% · 11.5 kg to go'), findsOneWidget);
      expect(find.byType(StatusBadge), findsNothing);
      await tester.tap(find.text('Edit'));
      await tester.tap(find.text('Back Squat'));
      expect(edits, 1);
      expect(opens, 1);
    });

    testWidgets('reached: one green badge and a complete bar', (tester) async {
      await pump(
        tester,
        goal: const ExerciseLiftGoal(exerciseId: 1, targetWeightKg: 100),
        pr: _squat,
      );
      expect(find.text('Reached'), findsOneWidget);
      expect(find.byType(StatusBadge), findsOneWidget);
      final bar = tester.widget<ProgressBar>(find.byType(ProgressBar));
      expect(bar.complete, isTrue);
    });

    testWidgets('not started: dash and a muted meta line', (tester) async {
      await pump(
        tester,
        goal: const ExerciseLiftGoal(exerciseId: 1, targetWeightKg: 60),
        dark: false,
      );
      expect(find.textContaining('–'), findsOneWidget);
      expect(find.text('Not logged yet · Quads'), findsOneWidget);
      expect(find.byType(StatusBadge), findsNothing);
    });
  });

  group('LiftGoalSheet', () {
    Future<LiftGoalResult?> open(
      WidgetTester tester, {
      required bool canRemove,
      required Future<void> Function() act,
    }) async {
      LiftGoalResult? result;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showLiftGoalSheet(
                  context,
                  exerciseName: 'Bench Press',
                  currentPr: 'PR 62.5 kg',
                  initialWeight: '67.5',
                  initialReps: '5',
                  canRemove: canRemove,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await act();
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('save returns the edited fields', (tester) async {
      final result = await open(
        tester,
        canRemove: false,
        act: () async {
          expect(find.text('Set a goal'), findsOneWidget);
          expect(find.text('Remove'), findsNothing);
          await tester.enterText(find.byType(TextField).first, '70');
          await tester.tap(find.text('Save goal'));
        },
      );
      expect(result?.action, LiftGoalAction.save);
      expect(result?.weightText, '70');
      expect(result?.repsText, '5');
    });

    testWidgets('remove is offered for an existing goal', (tester) async {
      final result = await open(
        tester,
        canRemove: true,
        act: () async {
          expect(find.text('Edit goal'), findsOneWidget);
          await tester.tap(find.text('Remove'));
        },
      );
      expect(result?.action, LiftGoalAction.remove);
    });
  });

  testWidgets('LiftRecordRow: tap, long press and goal flag', (tester) async {
    var taps = 0;
    var longPresses = 0;
    var goals = 0;
    await tester.pumpWidget(
      _host(
        LiftRecordRow(
          record: _squat,
          primaryMuscle: 'Quads',
          goal: const ExerciseLiftGoal(exerciseId: 1, targetWeightKg: 120),
          onTap: () => taps++,
          onLongPress: () => longPresses++,
          onSetGoal: () => goals++,
        ),
      ),
    );
    expect(find.text('100 kg'), findsOneWidget);
    expect(find.textContaining('Goal 120 kg × 5'), findsOneWidget);
    await tester.tap(find.text('Back Squat'));
    await tester.longPress(find.text('Back Squat'));
    await tester.tap(find.byTooltip('Edit goal'));
    expect((taps, longPresses, goals), (1, 1, 1));
  });
}
