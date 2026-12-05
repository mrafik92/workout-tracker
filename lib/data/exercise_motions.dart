import '../models/exercise_motion.dart';
import '../models/exercise_muscle_seed.dart';
import 'global_exercise_catalog.dart';
import 'motions/arms.dart';
import 'motions/back.dart';
import 'motions/cardio.dart';
import 'motions/chest.dart';
import 'motions/core.dart';
import 'motions/legs.dart';
import 'motions/shoulders.dart';

/// The figure for every global catalog exercise, keyed by `canonicalKey`
/// (docs/specs/2026-12-04-exercise-motion.md). Motions are written per body
/// region in `motions/`; this file joins them and marks each one's target
/// limbs from the catalog's primary muscles, so the accent always agrees
/// with the muscle data.
final Map<String, ExerciseMotion> exerciseMotions = _build();

/// The figure for [canonicalKey], or null for custom exercises and keys
/// without one.
ExerciseMotion? motionForKey(String? canonicalKey) =>
    canonicalKey == null ? null : exerciseMotions[canonicalKey];

/// Where each trainable muscle shows on the figure.
const Map<String, BodyPart> kMuscleBodyPart = {
  'Chest': BodyPart.torso,
  'Lats': BodyPart.torso,
  'Upper Back': BodyPart.torso,
  'Traps': BodyPart.torso,
  'Spinal Erectors': BodyPart.torso,
  'Abs': BodyPart.torso,
  'Obliques': BodyPart.torso,
  'Front Delts': BodyPart.upperArms,
  'Side Delts': BodyPart.upperArms,
  'Rear Delts': BodyPart.upperArms,
  'Biceps': BodyPart.upperArms,
  'Triceps': BodyPart.upperArms,
  'Forearms': BodyPart.forearms,
  'Quads': BodyPart.thighs,
  'Hamstrings': BodyPart.thighs,
  'Glutes': BodyPart.thighs,
  'Adductors': BodyPart.thighs,
  'Abductors': BodyPart.thighs,
  'Hip Flexors': BodyPart.thighs,
  'Calves': BodyPart.shins,
  'Neck': BodyPart.neck,
};

/// The body parts of an exercise's primary muscles.
Set<BodyPart> targetOf(List<ExerciseMuscleSeed> muscles) => {
  for (final m in muscles)
    if (m.role == ExerciseMuscleRole.primary) ?kMuscleBodyPart[m.muscle],
};

Map<String, ExerciseMotion> _build() {
  final all = <String, ExerciseMotion>{
    ...chestMotions,
    ...backMotions,
    ...shoulderMotions,
    ...armMotions,
    ...legMotions,
    ...coreMotions,
    ...cardioMotions,
  };
  return {
    for (final seed in kGlobalExerciseCatalog)
      if (all[seed.key] case final motion?)
        seed.key: motion.copyWith(
          target: targetOf(seed.muscles),
          primary: {
            for (final m in seed.muscles)
              if (m.role == ExerciseMuscleRole.primary) m.muscle,
          },
          secondary: {
            for (final m in seed.muscles)
              if (m.role != ExerciseMuscleRole.primary) m.muscle,
          },
        ),
  };
}
