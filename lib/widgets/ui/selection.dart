import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// One option of a [Segmented] control.
class SegmentOption<T> {
  const SegmentOption(this.value, this.label);

  final T value;
  final String label;
}

/// Switches between two to four views of the same content ("Volume /
/// Strength / Weight", "Goals / BW ratio / All lifts / Log").
/// `surfaceHigh` track, radius 12, height 40. The selected segment is a
/// `cta` fill with `onCta` text; the others are `textMuted`.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = context.type.meta;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(AppSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        children: [
          for (final o in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: o.value == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (o.value != selected) onChanged(o.value);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: o.value == selected ? c.cta : c.surfaceHigh,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Text(
                      o.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: o.value == selected
                          ? meta.copyWith(
                              color: c.onCta,
                              fontWeight: FontWeight.w700,
                            )
                          : meta,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A selectable option laid out in a `Wrap` with 8 gaps: filters, muscle
/// pickers, weekdays. `surfaceHigh`, radius 10, height 36, `body` text.
/// Selected: `cta` fill with `onCta` text. This is a control, not a
/// metadata pill: never use it to display a fact.
class Choice extends StatelessWidget {
  const Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;

  /// Called with the new selection state. Null disables the choice.
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final body = context.type.body;
    final fg = onSelected == null ? c.textFaint : (selected ? c.onCta : c.text);
    return Semantics(
      button: true,
      selected: selected,
      enabled: onSelected != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSelected == null ? null : () => onSelected!(!selected),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? c.cta : c.surfaceHigh,
            borderRadius: BorderRadius.circular(AppRadius.tile),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: body.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
