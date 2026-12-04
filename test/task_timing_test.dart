import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/services/notification_service.dart';
import 'package:workout_tracker/utils/task_timing.dart';

void main() {
  // Regression: the timing choices and Today's supplement rows showed the
  // stored Title Case value ("Pre-Workout").
  test('timings read in sentence case', () {
    expect(taskTimingLabel('Pre-Workout'), 'Pre-workout');
    expect(taskTimingLabel('Post-Workout'), 'Post-workout');
    expect(taskTimingLabel('Morning'), 'Morning');
    expect(taskTimingLabel(' evening '), 'Evening');
  });

  // Regression (#26): the reminder notification printed the stored value
  // while the app showed the sentence-case label.
  test('supplement reminders use the same timing label as the app', () {
    expect(
      NotificationService.formatSupplementReminderBody(
        dose: '5 g',
        timing: 'Pre-Workout',
      ),
      '5 g · Pre-workout',
    );
    expect(
      NotificationService.formatSupplementReminderBody(timing: 'Post-Workout'),
      'Post-workout',
    );
    expect(
      NotificationService.formatSupplementReminderBody(),
      'Time to take your supplement',
    );
  });
}
