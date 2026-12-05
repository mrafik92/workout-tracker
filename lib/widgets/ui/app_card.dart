import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'buttons.dart';
import 'fields.dart';
import 'list_row.dart';

/// The one card of the app: a `surface` block, radius 20, padding 16, no
/// border, lifted off the background by one soft `cardShadow`. Cards sit on the screen background; inside a card
/// the only other fill is an inset (field, tile, secondary button). Never
/// put a card inside a card.
///
/// Card anatomy: a [CardHeader], one headline (a stat or a title), one
/// visual or one list, at most one action. Lay children out with
/// `Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, …)`.
///
/// * [AppCard.hero] — the single hero card of a screen, with the faint
///   accent glow in its top-right corner.
/// * [AppCard.rows] — a list of [ListRow]s separated by hairlines (Hub,
///   settings, pickers).
class AppCard extends StatelessWidget {
  /// A plain card. Pass [onTap] to make the whole card tappable.
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.card),
  }) : hero = false,
       _rows = null;

  /// The hero card: one per screen at most ("Next workout").
  const AppCard.hero({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.card),
  }) : hero = true,
       _rows = null;

  /// A card holding a list of rows (usually [ListRow]s), with a hairline
  /// between each pair. Rows get the card's 16 side padding themselves so
  /// their tap highlight reaches the card's edges.
  const AppCard.rows({super.key, required List<Widget> children})
    : _rows = children,
      child = null,
      onTap = null,
      hero = false,
      padding = const EdgeInsets.symmetric(vertical: AppSpace.xs);

  final Widget? child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Whether this card draws the hero corner glow.
  final bool hero;

  final List<Widget>? _rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(AppRadius.card);

    Widget content;
    final rows = _rows;
    if (rows != null) {
      content = ListRowInset(
        horizontal: AppSpace.card,
        vertical: 10,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                const Divider(indent: AppSpace.card, endIndent: AppSpace.card),
              rows[i],
            ],
          ],
        ),
      );
    } else {
      content = child!;
    }
    content = Padding(padding: padding, child: content);

    if (onTap != null) {
      content = InkWell(
        onTap: onTap,
        borderRadius: radius,
        highlightColor: c.pressedOverlay,
        splashColor: c.pressedOverlay,
        child: content,
      );
    }

    // On the black background cards fade from neutral to a faint accent
    // tint towards the right, picking up the light behind them.
    if (c.cardTint.a > 0) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [c.cardTint.withValues(alpha: 0), c.cardTint],
          ),
        ),
        child: content,
      );
    }

    final card = Material(
      color: c.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: hero
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topRight,
                  radius: 1.25,
                  colors: [c.heroGlow, c.surfaceClear],
                  stops: const [0, 0.6],
                ),
              ),
              child: content,
            )
          : content,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: c.cardShadow,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: card,
    );
  }
}

/// The first line of a card: a `meta` label on the left and an optional
/// trailing item on the right — a plain value ("2 / 3"), a [Delta], a
/// [StatusBadge] or a [TextAction]. Use [eyebrow] for the hero card's caps
/// label ("NEXT WORKOUT").
///
/// Do not repeat this label as a heading above the card.
class CardHeader extends StatelessWidget {
  const CardHeader({
    super.key,
    required this.label,
    this.trailing,
    this.value,
    this.eyebrow = false,
  }) : assert(
         trailing == null || value == null,
         'Pass either a trailing widget or a plain value, not both',
       );

  /// The card's label, in sentence case ("Progressive overload").
  final String label;

  /// A plain trailing value in `meta` ("2 / 3"). Shortcut for a [Text].
  final String? value;

  /// A trailing widget: [Delta], [StatusBadge] or [TextAction].
  final Widget? trailing;

  /// Draw the label as a caps eyebrow (hero card only).
  final bool eyebrow;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final end =
        trailing ?? (value != null ? Text(value!, style: t.meta) : null);
    return Row(
      children: [
        Expanded(
          child: Text(
            eyebrow ? label.toUpperCase() : label,
            style: eyebrow
                ? t.eyebrow.copyWith(color: context.colors.accent)
                : t.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (end != null) ...[
          const SizedBox(width: AppSpace.sm),
          DenseActions(child: end),
        ],
      ],
    );
  }
}

/// An `eyebrow` caps label above a group of rows on list screens (Hub,
/// settings, pickers). Not for cards that already label themselves.
///
/// [GroupLabel.inCard] labels a group of rows inside a card (a circuit in a
/// workout): no side inset, so it lines up with the card's rows.
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.label, {super.key, this.trailing}) : inCard = false;

  const GroupLabel.inCard(this.label, {super.key, this.trailing})
    : inCard = true;

  /// Written in sentence case; shown in caps.
  final String label;

  /// Optional trailing item, usually a [TextAction] or a `meta` value.
  final Widget? trailing;

  /// Inside a card: aligned with the card's content, 4 above and below.
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: inCard
          ? const EdgeInsets.symmetric(vertical: AppSpace.xs)
          : const EdgeInsets.fromLTRB(4, AppSpace.sm, 4, AppSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: context.type.eyebrow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (trailing != null) DenseActions(child: trailing!),
        ],
      ),
    );
  }
}

/// A section of a dashboard (Today), after Philips Hue: a caps
/// [GroupLabel] with an optional trailing item ("Switch", "New", "2 / 3"),
/// then its cards 12 apart. Separate sections with [AppSpace.section].
///
/// The label names the section, so the cards inside drop their own
/// [CardHeader] label unless they hold more than one kind of thing.
class CardSection extends StatelessWidget {
  const CardSection({
    super.key,
    required this.label,
    this.trailing,
    required this.children,
  });

  /// Written in sentence case; shown in caps.
  final String label;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel(label, trailing: trailing),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.cardGap),
          children[i],
        ],
      ],
    );
  }
}

/// The top of a dashboard card: an [IconTile] and the card's [title]
/// (what it is), with an optional [trailing] action. Shared by [StatTile]
/// and the list cards beside it so their titles line up.
class TileHeader extends StatelessWidget {
  const TileHeader({
    super.key,
    required this.icon,
    required this.title,
    this.color,
    this.trailing,
  });

  final IconData icon;
  final String title;

  /// The icon's hue; `accent` by default, `gold` for PRs.
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconTile(icon: icon, color: color),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Text(
            title,
            style: context.type.body.copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpace.sm),
          DenseActions(child: trailing!),
        ],
      ],
    );
  }
}

/// A dashboard tile, after Philips Hue's room tiles: a [TileHeader] (icon
/// and title), then the [value] with its [unit], a `meta` [label] and an
/// optional [status] line (a [Delta], a verdict). The whole tile opens its
/// detail. Lay two side by side with [TileRow].
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    this.unit,
    required this.label,
    this.status,
    this.onTap,
  });

  final IconData icon;

  /// What the tile is ("Bodyweight"), next to the icon.
  final String title;

  /// The one number ("9 / 9", "70.2"), in `stat`.
  final String value;
  final String? unit;

  /// One `meta` line under the value ("Lifts progressed").
  final String label;

  /// One more line under [label], in its own colour ("▲ 6% vs week 1").
  final Widget? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TileHeader(icon: icon, title: title),
          const SizedBox(height: AppSpace.md),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: value, style: t.stat),
                if (unit != null) TextSpan(text: ' $unit', style: t.meta),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: t.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (status != null) ...[
            const SizedBox(height: AppSpace.xs),
            DefaultTextStyle.merge(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: status!,
            ),
          ],
        ],
      ),
    );
  }
}

/// Two [StatTile]s side by side, 12 apart, both as tall as the taller.
class TileRow extends StatelessWidget {
  const TileRow({super.key, required this.start, required this.end});

  final Widget start;
  final Widget end;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: start),
          const SizedBox(width: AppSpace.cardGap),
          Expanded(child: end),
        ],
      ),
    );
  }
}
