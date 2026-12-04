// The muscle-volume body map colours volume with one accent ramp and keeps
// the meaning colours for muscles flagged under or over their landmark.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/models/volume_landmark.dart';
import 'package:workout_tracker/models/weekly_muscle_volume.dart';
import 'package:workout_tracker/theme/app_theme.dart';
import 'package:workout_tracker/widgets/anatomical_body_map.dart';
import 'package:workout_tracker/widgets/volume_status_pill.dart';

const _landmark = VolumeLandmark(
  mv: 2,
  mev: 4,
  mavLow: 8,
  mavHigh: 14,
  mrv: 16,
);

WeeklyMuscleVolume _row(String muscle, double sets) => WeeklyMuscleVolume.from(
  muscle: muscle,
  region: 'Back',
  effectiveSets: sets,
  contributingSets: sets.ceil(),
  landmark: _landmark,
);

void main() {
  group('bodyMapFillFor', () {
    test('no sets stays bare, even though the status is undertrained', () {
      final r = _row('Lats', 0);
      expect(r.status, MuscleVolumeStatus.undertrained);
      expect(bodyMapFillFor(r), BodyMapFill.none);
      expect(bodyMapFillFor(null), BodyMapFill.none);
    });

    test('some sets below MEV is flagged under', () {
      expect(bodyMapFillFor(_row('Lats', 1.5)), BodyMapFill.under);
    });

    test('above MRV is flagged over', () {
      expect(bodyMapFillFor(_row('Lats', 17)), BodyMapFill.over);
    });

    test('in range splits MEV–MRV into three ramp steps', () {
      expect(bodyMapFillFor(_row('Lats', 4)), BodyMapFill.low);
      expect(bodyMapFillFor(_row('Lats', 7.5)), BodyMapFill.low);
      expect(bodyMapFillFor(_row('Lats', 10)), BodyMapFill.mid);
      expect(bodyMapFillFor(_row('Lats', 16)), BodyMapFill.high);
    });
  });

  for (final dark in [true, false]) {
    final theme = dark
        ? AppThemeData.dark(AppPaletteLibrary.defaultPalette)
        : AppThemeData.light(AppPaletteLibrary.defaultPalette);
    final c = theme.extension<AppColors>()!;

    test('${dark ? 'dark' : 'light'}: only flags use meaning colours', () {
      expect(bodyMapColor(BodyMapFill.none, c), c.surfaceHigh);
      expect(bodyMapColor(BodyMapFill.low, c), c.volumeRamp[0]);
      expect(bodyMapColor(BodyMapFill.high, c), c.accent);
      expect(bodyMapColor(BodyMapFill.under, c), c.volumeUnder);
      expect(bodyMapColor(BodyMapFill.over, c), c.volumeOver);
      expect(
        VolumeStatusStyle.of(MuscleVolumeStatus.optimal, c).color,
        c.textMuted,
      );
    });

    testWidgets('${dark ? 'dark' : 'light'}: map shows legend and readout', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnatomicalBodyMap(
                report: [_row('Lats', 1.5), _row('Chest', 10)],
                selectedMuscle: 'Lats',
                period: 'per rotation',
              ),
            ),
          ),
        ),
      );
      expect(find.text('Low to high'), findsOneWidget);
      expect(find.text('No sets'), findsOneWidget);
      expect(find.text('Lats'), findsOneWidget);
      expect(
        find.text('1.5 sets per rotation · MEV 4 · MRV 16'),
        findsOneWidget,
      );
      final status = tester.widget<Text>(find.text('Undertrained'));
      expect(status.style?.color, c.volumeUnder);
    });
  }
}
