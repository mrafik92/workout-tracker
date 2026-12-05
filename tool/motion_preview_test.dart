// Renders every exercise figure to PNG frames, for reviewing motions
// outside the app. Not part of CI (it lives outside test/).
//
//   MOTION_PREVIEW_DIR=/some/dir MOTION_KEYS=back_squats,bench_press \
//     flutter test tool/motion_preview_test.dart
//
// Writes <dir>/<theme>/<key>/<frame>.png. MOTION_KEYS (optional) limits the
// keys; MOTION_FRAMES (default 24) and MOTION_SIZE (default 240) tune it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/exercise_motions.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/ui/motion_figure.dart';

void main() {
  final dir = Platform.environment['MOTION_PREVIEW_DIR'];
  final keys = Platform.environment['MOTION_KEYS']
      ?.split(',')
      .where((k) => k.isNotEmpty)
      .toSet();
  final frames = int.parse(Platform.environment['MOTION_FRAMES'] ?? '24');
  final size = double.parse(Platform.environment['MOTION_SIZE'] ?? '240');
  final themes = (Platform.environment['MOTION_THEMES'] ?? 'dark').split(',');
  final style = Platform.environment['MOTION_STYLE'] == 'mannequin'
      ? FigureStyle.mannequin
      : FigureStyle.stick;

  testWidgets('render motion previews', (tester) async {
    if (dir == null) return;
    await tester.runAsync(() async {
      for (final theme in themes) {
        final c = theme == 'light' ? AppColors.light : AppColors.dark;
        for (final entry in exerciseMotions.entries) {
          if (keys != null && !keys.contains(entry.key)) continue;
          final out = Directory('$dir/$theme/${entry.key}')
            ..createSync(recursive: true);
          final m = entry.value;
          final painter = MotionPainter(
            motion: m,
            layout: MotionLayout.of(m, style: style),
            style: style,
            colors: MotionColors.of(c),
            phase: const AlwaysStoppedAnimation(0),
            stillPhase: m.stillPhase,
            animating: () => false,
          );
          for (var i = 0; i < frames; i++) {
            final rec = ui.PictureRecorder();
            final canvas = ui.Canvas(rec);
            canvas.drawColor(c.surfaceHigh, ui.BlendMode.src);
            painter.paintAt(canvas, ui.Size(size, size), i / frames);
            final img = await rec.endRecording().toImage(
              size.toInt(),
              size.toInt(),
            );
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            File(
              '${out.path}/${i.toString().padLeft(3, '0')}.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
          }
        }
      }
    });
  });
}
