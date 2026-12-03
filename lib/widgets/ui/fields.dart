import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A tappable value inset: weight or reps in a set row ("80 kg", "8 reps").
/// `surfaceHigh`, radius 12, height 44, centred `body` text. [focused] draws
/// the 1.5 `accent` ring while its keypad is open. An empty [value] shows
/// [placeholder] in `textFaint`.
///
/// This is a display, not a text field: it hands taps to [onTap] (the
/// session screen opens its own keypad). For free text use a stock
/// `TextField`, which the theme already styles to match.
class ValueField extends StatelessWidget {
  const ValueField({
    super.key,
    required this.value,
    this.unit,
    this.onTap,
    this.focused = false,
    this.placeholder = '–',
    this.semanticLabel,
  });

  /// The number as text ("77.5"). Empty shows [placeholder].
  final String value;

  /// Unit after the number ("kg", "reps", "s").
  final String? unit;
  final VoidCallback? onTap;
  final bool focused;
  final String placeholder;

  /// What the field holds, for screen readers ("Weight, set 3").
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final empty = value.isEmpty;
    final text = empty ? placeholder : (unit == null ? value : '$value $unit');
    final radius = BorderRadius.circular(AppRadius.control);
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      value: text,
      child: Material(
        color: c.surfaceHigh,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: c.pressedOverlay,
          splashColor: c.pressedOverlay,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: focused ? Border.all(color: c.accent, width: 1.5) : null,
            ),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.body.copyWith(color: empty ? c.textFaint : c.text),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks a set, task or supplement as done. 36 square, radius 10.
/// Off: `surfaceHigh`. On: `success` with a dark check. Pair a done row's
/// title with `textMuted` instead of striking it through.
class DoneToggle extends StatelessWidget {
  const DoneToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;

  /// Called with the new value. Null shows a read-only toggle.
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      checked: value,
      label: semanticLabel,
      button: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: value ? c.success : c.surfaceHigh,
            borderRadius: BorderRadius.circular(AppRadius.tile),
          ),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: value ? 1 : 0,
            child: Icon(Icons.check_rounded, size: 22, color: c.onSolid),
          ),
        ),
      ),
    );
  }
}

/// A small square icon holder at the start of a row: 36, radius 10,
/// `surfaceHigh` with an 18 icon in `textMuted`. [active] tints it
/// (`wash(accent)` with an `accent` icon) for the selected or current item.
/// [circle] is for a person (profile row).
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.active = false,
    this.circle = false,
  });

  final IconData icon;
  final bool active;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: active ? c.wash(c.accent) : c.surfaceHigh,
        borderRadius: circle ? null : BorderRadius.circular(AppRadius.tile),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
      child: Icon(icon, size: 18, color: active ? c.accent : c.textMuted),
    );
  }
}
