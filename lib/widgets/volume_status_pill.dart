import 'package:flutter/material.dart';

import '../models/weekly_muscle_volume.dart';
import '../theme/app_theme.dart';

/// How one of the three muscle-volume statuses is shown. Only a flagged
/// status carries a colour: under is `volumeUnder` (gold in dark), over is
/// `volumeOver` (red). Optimal is plain `textMuted`, so colour on the report
/// always means "look at this". The label is always written out, so the
/// status never depends on colour alone.
class VolumeStatusStyle {
  final Color color;
  final String label;

  /// Whether this status is flagged (under or over its landmark).
  final bool flagged;

  const VolumeStatusStyle({
    required this.color,
    required this.label,
    required this.flagged,
  });

  static VolumeStatusStyle of(MuscleVolumeStatus status, AppColors colors) {
    switch (status) {
      case MuscleVolumeStatus.undertrained:
        return VolumeStatusStyle(
          color: colors.volumeUnder,
          label: 'Undertrained',
          flagged: true,
        );
      case MuscleVolumeStatus.optimal:
        return VolumeStatusStyle(
          color: colors.textMuted,
          label: 'Optimal',
          flagged: false,
        );
      case MuscleVolumeStatus.overtrained:
        return VolumeStatusStyle(
          color: colors.volumeOver,
          label: 'Overtrained',
          flagged: true,
        );
    }
  }
}

/// A muscle's volume status as text on the right of its row: "Undertrained"
/// in gold, "Overtrained" in red, "Optimal" muted. No container: this is
/// the row's one status, not a pill.
class VolumeStatusText extends StatelessWidget {
  final MuscleVolumeStatus status;
  const VolumeStatusText({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final style = VolumeStatusStyle.of(status, context.colors);
    return Text(
      style.label,
      maxLines: 1,
      style: context.type.meta.copyWith(
        color: style.color,
        fontWeight: style.flagged ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
