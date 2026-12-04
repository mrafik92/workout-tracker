import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A tappable value inset: weight or reps in a set row ("80 kg", "8 reps").
/// `surfaceHigh`, radius 12, height 44, centred `body` text. [focused] draws
/// the 1.5 `accent` ring (the field being edited, or the current set of a
/// workout). An empty [value] shows [placeholder] in `textFaint`; [dim]
/// shows the value in `textMuted` (upcoming sets).
///
/// Pass [onDecrement] and [onIncrement] to add a minus and a plus at the
/// two ends of the same inset (reps ±1 on the current set). Each end is a
/// 36 wide tap zone, so the field needs about 130 of width.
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
    this.dim = false,
    this.placeholder = '–',
    this.semanticLabel,
    this.onDecrement,
    this.onIncrement,
  });

  /// The number as text ("77.5"). Empty shows [placeholder].
  final String value;

  /// Unit after the number ("kg", "reps", "s").
  final String? unit;
  final VoidCallback? onTap;
  final bool focused;

  /// Muted value, for rows that are not done yet.
  final bool dim;
  final String placeholder;

  /// What the field holds, for screen readers ("Weight, set 3").
  final String? semanticLabel;

  /// Optional minus at the start of the inset.
  final VoidCallback? onDecrement;

  /// Optional plus at the end of the inset.
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final empty = value.isEmpty;
    final text = empty ? placeholder : (unit == null ? value : '$value $unit');
    final radius = BorderRadius.circular(AppRadius.control);
    final stepper = onDecrement != null || onIncrement != null;

    Widget label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: t.body.copyWith(
        color: empty ? c.textFaint : (dim ? c.textMuted : c.text),
      ),
    );

    Widget body;
    if (!stepper) {
      body = InkWell(
        onTap: onTap,
        highlightColor: c.pressedOverlay,
        splashColor: c.pressedOverlay,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          child: label,
        ),
      );
    } else {
      body = SizedBox(
        height: 44,
        child: Row(
          children: [
            _StepZone(
              icon: Icons.remove_rounded,
              tooltip: 'Decrease',
              onTap: onDecrement,
            ),
            Expanded(
              child: InkWell(
                onTap: onTap,
                highlightColor: c.pressedOverlay,
                splashColor: c.pressedOverlay,
                child: Center(child: label),
              ),
            ),
            _StepZone(
              icon: Icons.add_rounded,
              tooltip: 'Increase',
              onTap: onIncrement,
            ),
          ],
        ),
      );
    }

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      value: text,
      child: Material(
        color: c.surfaceHigh,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: focused ? Border.all(color: c.accent, width: 1.5) : null,
          ),
          child: body,
        ),
      ),
    );
  }
}

/// A `meta` label over one control in a form: "Sets" over a [ValueField],
/// "Tracking mode" over a [Segmented], "Coaching note" over a `TextField`.
/// [hint] adds a short `textFaint` note after the label ("optional").
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
  });

  final String label;

  /// Shown after the label in `textFaint` ("optional").
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpace.xs,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              if (hint != null)
                TextSpan(
                  text: ' · $hint',
                  style: t.meta.copyWith(color: context.colors.textFaint),
                ),
            ],
          ),
          style: t.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        child,
      ],
    );
  }
}

class _StepZone extends StatelessWidget {
  const _StepZone({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        onTap: onTap,
        highlightColor: c.pressedOverlay,
        splashColor: c.pressedOverlay,
        child: SizedBox(
          width: 36,
          height: 44,
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? c.textFaint : c.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Marks a set, task or supplement as done. 36 square, radius 10.
/// Off: `surfaceHigh`. On: `success` with a dark check. Pair a done row's
/// title with `textMuted` instead of striking it through. Pass [size] 44
/// where it is the main control of a row (the current set of a workout).
class DoneToggle extends StatelessWidget {
  const DoneToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.size = 36,
  });

  final bool value;

  /// Side of the square: 36, or 44 for the current set of a workout.
  final double size;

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
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: value ? c.success : c.surfaceHigh,
            borderRadius: BorderRadius.circular(AppRadius.tile),
          ),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: value ? 1 : 0,
            child: Icon(
              Icons.check_rounded,
              size: size * 0.6,
              color: c.onSolid,
            ),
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

/// A date in the [IconTile] shape at the start of a dated row (a logged
/// session): 36 square, radius 10, `surfaceHigh`, the day number in `body`
/// weight 700 over the short weekday in `textMuted`. [active] tints it
/// like an active [IconTile] (`wash(accent)`, `accent` text) for the
/// latest or current item.
class DateTile extends StatelessWidget {
  const DateTile({super.key, required this.date, this.active = false});

  final DateTime date;
  final bool active;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final weekday = _weekdays[date.weekday - 1];
    return Semantics(
      label: '$weekday ${date.day}',
      excludeSemantics: true,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? c.wash(c.accent) : c.surfaceHigh,
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
        padding: const EdgeInsets.all(2),
        // Scales down rather than overflowing under a large text scale.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${date.day}',
                style: t.body.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: active ? c.accent : c.text,
                ),
              ),
              Text(
                weekday,
                style: t.axis.copyWith(
                  height: 1.1,
                  color: active ? c.accent : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
