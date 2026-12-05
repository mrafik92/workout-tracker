import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// The "How it moves" block of the exercise editor: a looping [preview] of
/// the exercise and, for a custom exercise, the controls that choose what it
/// shows (spec docs/specs/2026-12-04-exercise-motion.md):
///
/// - "Moves like": borrow a catalog exercise's figure ([movesLikeName]).
/// - Attach, replace or remove a picture or GIF ([hasPicture]); a picture
///   wins over the borrowed figure.
///
/// Catalog exercises show only the preview: their figure is fixed.
class ExerciseFigureField extends StatelessWidget {
  const ExerciseFigureField({
    super.key,
    required this.preview,
    required this.custom,
    this.movesLikeName,
    this.hasPicture = false,
    this.onPickMovesLike,
    this.onClearMovesLike,
    this.onAttachPicture,
    this.onRemovePicture,
  });

  /// Side of the preview square.
  static const double previewSize = 168;

  final Widget preview;
  final bool custom;
  final String? movesLikeName;
  final bool hasPicture;
  final VoidCallback? onPickMovesLike;
  final VoidCallback? onClearMovesLike;
  final VoidCallback? onAttachPicture;
  final VoidCallback? onRemovePicture;

  @override
  Widget build(BuildContext context) {
    return LabeledField(
      label: 'How it moves',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          Center(
            child: SizedBox.square(dimension: previewSize, child: preview),
          ),
          if (custom) ...[
            ListRow(
              title: 'Moves like',
              subtitle: movesLikeName ?? 'Borrow a catalog exercise’s figure',
              onTap: onPickMovesLike,
              trailing: movesLikeName == null
                  ? null
                  : IconAction.bare(
                      icon: Icons.close_rounded,
                      tooltip: 'Clear moves like',
                      onPressed: onClearMovesLike,
                    ),
            ),
            SecondaryButton(
              label: hasPicture ? 'Replace picture' : 'Attach picture or GIF',
              icon: Icons.image_outlined,
              onPressed: onAttachPicture,
            ),
            if (hasPicture)
              Center(
                child: TextAction(
                  label: 'Remove picture',
                  color: context.colors.danger,
                  onPressed: onRemovePicture,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
