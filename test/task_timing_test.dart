import 'package:flutter_test/flutter_test.dart';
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
}
