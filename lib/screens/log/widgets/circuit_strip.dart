import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/state_flood.dart';
import 'session_top_bar.dart';

/// One cell of a [CircuitStrip]: a small label ("Now", "Then") over what it
/// is ("Dips", "Rest 1:30").
@immutable
class CircuitStripItem {
  const CircuitStripItem({
    required this.label,
    required this.title,
    this.isCurrent = false,
  });

  final String label;
  final String title;

  /// The exercise being done now: raised cell, full-strength text.
  final bool isCurrent;
}

/// The chain of a circuit round on Lift (session spec §4 "Circuit"):
/// Now / Then / Then, as equal cells in one row.
///
/// Presentational; the host decides how many cells (two or three read best
/// at phone width) and their text. Colours come from [SessionInk.of].
class CircuitStrip extends StatelessWidget {
  const CircuitStrip({super.key, required this.items});

  final List<CircuitStripItem> items;

  /// Height of a cell.
  static const double cellHeight = 52;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpace.sm),
          Expanded(child: _Cell(item: items[i])),
        ],
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.item});

  final CircuitStripItem item;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final current = item.isCurrent;
    return Semantics(
      label: '${item.label}, ${item.title}',
      excludeSemantics: true,
      child: Container(
        height: CircuitStrip.cellHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        decoration: BoxDecoration(
          color: current ? ink.raised(context) : ink.inset,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.eyebrow.copyWith(letterSpacing: 0, color: ink.muted),
            ),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.body.copyWith(
                fontWeight: current ? FontWeight.w700 : FontWeight.w600,
                color: current ? ink.text : ink.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
