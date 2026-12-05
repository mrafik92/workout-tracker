import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/exercise_motions.dart';
import '../database/app_database.dart';
import '../models/exercise_motion.dart';
import '../providers/exercise_media_provider.dart';
import 'ui/ui.dart';

/// The catalog key whose figure shows [exercise]: the catalog exercise a
/// custom one "moves like" (`motion_key`, schema v30), else its own key.
String? exerciseMotionKey(Exercise exercise) =>
    exercise.motionKey ?? exercise.canonicalKey;

/// The figure that shows how [exercise] moves, or null when there is none.
ExerciseMotion? exerciseMotionOf(Exercise exercise) =>
    motionForKey(exerciseMotionKey(exercise));

/// True when [exercise] has something better than the placeholder to show.
bool exerciseHasMedia(Exercise exercise) =>
    exercise.mediaFile != null || exerciseMotionOf(exercise) != null;

/// How an exercise is done, wherever it is shown (spec
/// docs/specs/2026-12-04-exercise-motion.md):
///
/// 1. a picture or GIF the athlete attached ([file], or [mediaFile] in the
///    media store),
/// 2. otherwise the drawn figure for [motionKey],
/// 3. otherwise a quiet placeholder.
///
/// [size] null fills the parent's width as a square. [animate] false shows
/// a still (list thumbnails); attached GIFs play either way. [plays] makes
/// a drawn figure perform that many reps and then hold the still.
class ExerciseMedia extends ConsumerWidget {
  /// What [exercise] shows.
  ExerciseMedia({
    Key? key,
    required Exercise exercise,
    double? size,
    bool animate = true,
    int? plays,
    double radius = AppRadius.control,
  }) : this.raw(
         key: key,
         label: exercise.name,
         motionKey: exerciseMotionKey(exercise),
         mediaFile: exercise.mediaFile,
         size: size,
         animate: animate,
         plays: plays,
         radius: radius,
       );

  /// A still, list-row sized thumbnail (library and picker rows).
  ExerciseMedia.thumbnail({Key? key, required Exercise exercise})
    : this(
        key: key,
        exercise: exercise,
        size: thumbSize,
        animate: false,
        radius: AppRadius.tile,
      );

  /// From parts, for an exercise being edited (a picked [file] that is not
  /// in the store yet, a "moves like" choice not saved yet).
  const ExerciseMedia.raw({
    super.key,
    required this.label,
    this.motionKey,
    this.mediaFile,
    this.file,
    this.size,
    this.animate = true,
    this.plays,
    this.radius = AppRadius.control,
  });

  /// Side of a [ExerciseMedia.thumbnail].
  static const double thumbSize = 44;

  /// The exercise name, read by screen readers.
  final String label;
  final String? motionKey;

  /// A file name in the media store.
  final String? mediaFile;

  /// A picture anywhere on disk; wins over [mediaFile].
  final File? file;
  final double? size;
  final bool animate;

  /// Reps a drawn figure performs before holding still; null loops.
  final int? plays;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var picture = file;
    if (picture == null && mediaFile != null) {
      picture = ref
          .watch(exerciseMediaStoreProvider)
          .value
          ?.fileFor(mediaFile!);
    }
    if (picture != null && picture.existsSync()) {
      return _frame(
        context,
        Image.file(
          picture,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          semanticLabel: label,
          errorBuilder: (ctx, _, _) => _figure(ctx),
        ),
      );
    }
    return _figure(context);
  }

  Widget _figure(BuildContext context) {
    final motion = motionForKey(motionKey);
    if (motion != null) {
      return MotionFigure(
        motion: motion,
        animate: animate,
        plays: plays,
        size: size,
        radius: radius,
        semanticLabel: label,
      );
    }
    final dim = size;
    return _frame(
      context,
      Center(
        child: Icon(
          Icons.fitness_center_rounded,
          color: context.colors.textFaint,
          size: dim == null ? 40 : (dim * 0.42).clamp(14.0, 40.0),
          semanticLabel: label,
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, Widget child) {
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(color: context.colors.surfaceHigh, child: child),
    );
    return size == null
        ? AspectRatio(aspectRatio: 1, child: box)
        : SizedBox.square(dimension: size, child: box);
  }
}

/// Opens a sheet with [exercise]'s figure at full width, looping.
Future<void> showExerciseMediaSheet(BuildContext context, Exercise exercise) {
  final drawn =
      exercise.mediaFile == null && exerciseMotionOf(exercise) != null;
  return showAppSheet<void>(
    context,
    builder: (ctx) => AppSheet(
      title: exercise.name,
      subtitle: drawn ? 'Blue marks the muscles doing the work' : null,
      child: ExerciseMedia(exercise: exercise, radius: AppRadius.card),
    ),
  );
}
