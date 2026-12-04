import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/database/app_database.dart';
import 'package:workout_tracker/providers/challenges_providers.dart';
import 'package:workout_tracker/screens/challenges/challenge_attempt_sheet.dart';
import 'package:workout_tracker/theme/app_theme.dart';

ChallengeViewData _plank({List<ChallengeAttempt> attempts = const []}) {
  final now = DateTime.utc(2026, 12, 1);
  return ChallengeViewData(
    challenge: Challenge(
      syncId: 'c',
      updatedAt: now,
      id: 1,
      exerciseId: 1,
      targetDurationSeconds: 90,
      isCompleted: false,
      createdAt: now,
    ),
    exercise: Exercise(
      syncId: 'e',
      updatedAt: now,
      id: 1,
      name: 'Plank',
      category: 'Abs',
      isTimed: true,
      trackingMode: 'timed',
      muscleNeedsReview: false,
      archived: false,
      deprecated: false,
    ),
    attempts: attempts,
    milestones: const [],
  );
}

Future<void> _open(WidgetTester tester, ChallengeViewData data) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppThemeData.dark(),
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(
              onPressed: () => showChallengeAttemptSheet(context, ref, data),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  // Regression: before the first attempt the header read "Best 0:00".
  testWidgets('a challenge with no attempts says so instead of Best 0:00', (
    tester,
  ) async {
    await _open(tester, _plank());
    expect(find.text('No attempts yet · goal 1:30'), findsOneWidget);
    expect(find.textContaining('Best 0:00'), findsNothing);
  });

  testWidgets('with attempts the header shows the best one', (tester) async {
    final attempt = ChallengeAttempt(
      syncId: 'a',
      updatedAt: DateTime.utc(2026, 12, 2),
      id: 1,
      challengeId: 1,
      weightKg: 0,
      reps: 0,
      durationSeconds: 37,
      date: DateTime(2026, 12, 2),
    );
    await _open(tester, _plank(attempts: [attempt]));
    expect(find.text('Best 0:37 · goal 1:30 · last 0:37'), findsOneWidget);
  });
}
