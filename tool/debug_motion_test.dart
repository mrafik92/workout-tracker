// Prints one motion's solved skeleton: KEY=<canonicalKey> T=<phase>
//   flutter test tool/debug_motion_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/exercise_motions.dart';

void main() {
  test('print skeleton', () {
    final key = Platform.environment['KEY'];
    if (key == null) return;
    final m = exerciseMotions[key]!;
    final t = double.parse(Platform.environment['T'] ?? '0');
    final s = m.skeletonAt(t);
    final named = {
      'pelvis': s.pelvis,
      'neck': s.neck,
      'head': s.head,
      'lShoulder': s.lShoulder,
      'rShoulder': s.rShoulder,
      'lElbow': s.lElbow,
      'rElbow': s.rElbow,
      'lHand': s.lHand,
      'rHand': s.rHand,
      'lKnee': s.lKnee,
      'rKnee': s.rKnee,
      'lAnkle': s.lAnkle,
      'rAnkle': s.rAnkle,
      'lToe': s.lToe,
      'rToe': s.rToe,
    };
    // ignore: avoid_print
    named.forEach((k, v) => print('$k: $v'));
  });
}
