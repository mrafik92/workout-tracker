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
///
/// Where a pick has two ranks (a primary and secondary muscles), pass
/// [soft] for the second rank: when selected it fills with `wash(accent)`
/// and `accent` text, so the white primary still stands out.
class Choice extends StatelessWidget {
  const Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.soft = false,
    this.semanticValue,
  });

  final String label;
  final bool selected;

  /// Second-rank selection: `wash(accent)` fill, `accent` text.
  final bool soft;

  /// What screen readers hear after the label ("primary", "secondary").
  final String? semanticValue;

  /// Called with the new selection state. Null disables the choice.
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final body = context.type.body;
    final soft = selected && this.soft;
    final fg = onSelected == null
        ? c.textFaint
        : (soft ? c.accent : (selected ? c.onCta : c.text));
    final fill = soft ? c.wash(c.accent) : (selected ? c.cta : c.surfaceHigh);
    return Semantics(
      button: true,
      selected: selected,
      enabled: onSelected != null,
      value: semanticValue,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSelected == null ? null : () => onSelected!(!selected),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: fill,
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

/// One drum column of a [WheelPicker]: an age, the whole kilos of a weight,
/// the half-kilo digit. The selected item is `statSmall` in `text`; the
/// others fade out with distance. No fill of its own: the [WheelPicker]
/// draws the selection band behind every column.
class WheelColumn {
  const WheelColumn({
    required this.itemCount,
    required this.label,
    required this.initialIndex,
    required this.onChanged,
    this.width = 88,
  });

  final int itemCount;

  /// Text for the item at an index ("25", "0", "5").
  final String Function(int index) label;
  final int initialIndex;
  final ValueChanged<int> onChanged;
  final double width;
}

/// A drum picker for a number in a sheet (age, height, a weight): one or
/// more [WheelColumn]s side by side, optional `meta` [separators] between
/// them ("." for a decimal) and a [unit] after the last ("yrs", "kg").
/// A `surfaceHigh` band (radius 12, 44 high) marks the selected row.
/// Flat: no gradients or borders; the unselected rows fade by opacity.
///
/// ```dart
/// WheelPicker(columns: [WheelColumn(itemCount: 91, label: (i) => '${i + 10}',
///     initialIndex: 15, onChanged: (i) => age = i + 10)], unit: 'yrs')
/// ```
class WheelPicker extends StatelessWidget {
  const WheelPicker({
    super.key,
    required this.columns,
    this.separators = const [],
    this.unit,
    this.height = 220,
  });

  final List<WheelColumn> columns;

  /// Text between column i and i + 1 (length `columns.length - 1`, or empty).
  final List<String> separators;
  final String? unit;
  final double height;

  static const double _extent = 44;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final sepStyle = t.statSmall.copyWith(color: c.textMuted);
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: _extent,
            decoration: BoxDecoration(
              color: c.surfaceHigh,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < columns.length; i++) ...[
                _WheelDrum(column: columns[i], extent: _extent),
                if (i < separators.length && i < columns.length - 1)
                  Text(separators[i], style: sepStyle),
              ],
              if (unit != null)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpace.xs),
                  child: Text(
                    unit!,
                    style: t.body.copyWith(color: c.textMuted),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WheelDrum extends StatefulWidget {
  const _WheelDrum({required this.column, required this.extent});

  final WheelColumn column;
  final double extent;

  @override
  State<_WheelDrum> createState() => _WheelDrumState();
}

class _WheelDrumState extends State<_WheelDrum> {
  late final FixedExtentScrollController _ctrl = FixedExtentScrollController(
    initialItem: widget.column.initialIndex,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.type.statSmall.copyWith(color: context.colors.text);
    final col = widget.column;
    return SizedBox(
      width: col.width,
      child: ListWheelScrollView.useDelegate(
        controller: _ctrl,
        itemExtent: widget.extent,
        perspective: 0.004,
        diameterRatio: 1.5,
        overAndUnderCenterOpacity: 0.4,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: col.onChanged,
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: col.itemCount,
          builder: (_, i) => Center(child: Text(col.label(i), style: style)),
        ),
      ),
    );
  }
}
