import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'fields.dart';

/// Insets that [ListRow]s below this widget use. [AppCard.rows] sets it so
/// rows reach the card's edges; you rarely need it directly.
class ListRowInset extends InheritedWidget {
  const ListRowInset({
    super.key,
    required this.horizontal,
    required this.vertical,
    required super.child,
  });

  final double horizontal;
  final double vertical;

  static ListRowInset? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListRowInset>();

  @override
  bool updateShouldNotify(ListRowInset old) =>
      old.horizontal != horizontal || old.vertical != vertical;
}

/// One line of a list: optional [IconTile], `body` title, `meta` subtitle,
/// and a trailing value, widget or chevron. No box per row; group rows in
/// [AppCard.rows] (hairlines between) or a plain [AppCard] column.
///
/// A row with [onTap] gets a chevron unless [trailing] is given or
/// [chevron] is false. [onLongPress] adds a secondary action (delete a
/// record) on rows that also open something on tap. [done] mutes the title (for completed tasks: pair it
/// with a green [DoneToggle], never strike-through). [destructive] draws
/// the title in `danger` for an action that deletes or clears data
/// ("Clear all sessions and PRs"); the icon stays muted.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconActive = false,
    this.leading,
    this.value,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.chevron,
    this.done = false,
    this.destructive = false,
    this.below,
  });

  final String title;
  final String? subtitle;

  /// Shown in an [IconTile]. Ignored when [leading] is given.
  final IconData? icon;
  final bool iconActive;

  /// Custom leading widget (e.g. a round [IconTile] for a person).
  final Widget? leading;

  /// Trailing plain value in `meta` ("181", "10 sessions").
  final String? value;

  /// Trailing widget: `Switch`, [DoneToggle], [StatusBadge], [Delta].
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Optional long-press action. Does not add a chevron on its own.
  final VoidCallback? onLongPress;

  /// Force the chevron on or off. Defaults to on when tappable and there
  /// is no [trailing] widget.
  final bool? chevron;
  final bool done;

  /// Title in `danger`: a row that deletes or clears data.
  final bool destructive;

  /// A small widget under the subtitle ([DayDots]).
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final inset = ListRowInset.maybeOf(context);
    final showChevron = chevron ?? (onTap != null && trailing == null);
    final lead =
        leading ??
        (icon != null
            ? IconTile(
                icon: icon!,
                active: iconActive,
                color: destructive ? c.danger : null,
              )
            : null);

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpace.rowMin),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inset?.horizontal ?? 0,
          vertical: inset?.vertical ?? 6,
        ),
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: AppSpace.md)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: done
                        ? t.body.copyWith(color: c.textMuted)
                        : destructive
                        ? t.body.copyWith(color: c.danger)
                        : t.body,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.meta,
                    ),
                  if (below != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    below!,
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: AppSpace.sm),
              Text(value!, style: t.meta),
            ],
            if (trailing != null) ...[
              const SizedBox(width: AppSpace.sm),
              trailing!,
            ],
            if (showChevron) ...[
              const SizedBox(width: AppSpace.xs),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.textFaint),
            ],
          ],
        ),
      ),
    );

    if (onTap == null && onLongPress == null) return row;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      highlightColor: c.pressedOverlay,
      splashColor: c.pressedOverlay,
      child: row,
    );
  }
}
