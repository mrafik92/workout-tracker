import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/exercise_motions.dart';
import 'package:workout_tracker/models/exercise_motion.dart';
import 'package:workout_tracker/widgets/ui/motion_figure.dart';

/// Pairs of body parts that overlap on screen in two frames in a row but
/// swap which one is in front: a part jumping in front of or behind
/// another mid-rep.
List<String> pops(ExerciseMotion m, {bool byMiddle = false}) {
  const frames = 48;
  final shots = [
    for (var i = 0; i < frames; i++)
      debugMannequinOrder(m, i / frames, byMiddle: byMiddle),
  ];
  final out = <String>[];
  for (var i = 0; i < frames; i++) {
    final a = shots[i], b = shots[(i + 1) % frames];
    for (final pair in a.overlaps.intersection(b.overlaps)) {
      if (pair.contains('prop')) continue;
      final [x, y] = pair.split('|');
      final before = a.order.indexOf(x) < a.order.indexOf(y);
      final after = b.order.indexOf(x) < b.order.indexOf(y);
      if (before != after) out.add('$pair@$i');
    }
  }
  return out;
}

void main() {
  // Regression: parts were ordered by the depth of their middles, so a
  // near arm raised forward or a near thigh in a squat dropped behind the
  // chest for a few frames.
  test('common lifts never flip a body part in front of or behind another', () {
    const keys = [
      'back_squats',
      'goblet_squats',
      'deadlifts',
      'romanian_deadlifts',
      'bench_press',
      'overhead_press',
      'db_front_raises',
      'db_lateral_raises',
      'bb_curls',
      'db_curls',
      'hammer_curls',
      'pull_ups',
      'chin_ups',
      'lat_pulldowns',
      'bb_rows',
      'walking_lunges',
      'rope_tricep_pushdowns',
      'plank',
    ];
    for (final k in keys) {
      final m = exerciseMotions[k];
      expect(m, isNotNull, reason: k);
      expect(pops(m!), isEmpty, reason: k);
    }
  });

  test('flips across the catalogue stay rare', () {
    var before = 0, now = 0;
    for (final m in exerciseMotions.values) {
      before += pops(m, byMiddle: true).length;
      now += pops(m).length;
    }
    // About 1,080 with the old order; what is left are limbs that really
    // cross level with each other (twists, hands passing the shins).
    expect(before, greaterThan(800));
    expect(now, lessThan(200));
  });
}
