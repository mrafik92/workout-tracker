import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';

/// "Reps left in the tank?": one row of six buttons, 0 to 5+ (session spec
/// §5 "RIR"). Shown on Rest, on Set up when there is no rest, and on Finish
/// for the last set; it is optional and never blocks.
///
/// - [value] is the logged RIR. A value of 5 or more selects "5+"; a legacy
///   half step (2.5) selects nothing and stays as logged until a button is
///   pressed.
/// - [onSelected] gets 0 to 5 ("5+" is 5). Pressing the selected button
///   again calls it again; the host decides whether that is a no-op.
/// - [target] shows "Target N" on the right of the title.
///
/// Colours come from [SessionInk.of], so it works on the iron ground and
/// inside a [StateFlood]. It holds no state and no `GlobalKey`.
class RirRow extends StatelessWidget {
  const RirRow({
    super.key,
    required this.value,
    required this.onSelected,
    this.target,
    this.title = 'Reps left in the tank?',
  });

  /// The highest value offered; its button reads "5+".
  static const int maxValue = 5;

  /// The selected RIR, or null for none yet.
  final double? value;

  /// A button was pressed, with 0 to [maxValue].
  final ValueChanged<int>? onSelected;

  /// The target RIR for this set, or null to hide the hint.
  final double? target;

  final String title;

  /// Whether the button for [rir] shows as selected for [value].
  static bool isSelected(int rir, double? value) {
    if (value == null) return false;
    if (rir == maxValue) return value >= maxValue;
    return value == rir;
  }

  static String _format(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  static String _semantics(int rir) => switch (rir) {
    maxValue => '$maxValue or more reps left',
    1 => '1 rep left',
    _ => '$rir reps left',
  };

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final target = this.target;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: ink.text,
                ),
              ),
            ),
            if (target != null) ...[
              const SizedBox(width: AppSpace.sm),
              Text(
                'Target ${_format(target)}',
                style: type.meta.copyWith(color: ink.muted),
              ),
            ],
          ],
        ),
        const SizedBox(height: _gap),
        Row(
          children: [
            for (var rir = 0; rir <= maxValue; rir++) ...[
              if (rir > 0) const SizedBox(width: _buttonGap),
              Expanded(
                child: _RirButton(
                  label: rir == maxValue ? '$maxValue+' : '$rir',
                  semanticsLabel: _semantics(rir),
                  selected: isSelected(rir, value),
                  onPressed: onSelected == null ? null : () => onSelected!(rir),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  static const double _gap = 10;
  static const double _buttonGap = 6;
}

class _RirButton extends StatelessWidget {
  const _RirButton({
    required this.label,
    required this.semanticsLabel,
    required this.selected,
    required this.onPressed,
  });

  static const double height = 52;

  final String label;
  final String semanticsLabel;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    // Selected is the ink's primary pair: chalk with iron on the ground and
    // the dark floods, iron with chalk on yellow and white.
    final fill = selected ? ink.primary : ink.inset;
    final fg = selected ? ink.onPrimary : ink.text;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onPressed != null,
      label: semanticsLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.button),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style: context.type.headline.copyWith(color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
