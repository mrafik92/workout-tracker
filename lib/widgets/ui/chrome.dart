import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'buttons.dart';
import 'fields.dart';

/// The top of every screen. Opaque `background` that also covers the status
/// bar, so content never scrolls under it. Put it above the scrolling body:
///
/// ```dart
/// Column(children: [
///   ScreenHeader(title: 'Hub'),
///   Expanded(child: ListView(...)),
/// ])
/// ```
///
/// * [ScreenHeader] — a tab root: optional `meta` line, `display` title,
///   optional trailing [IconAction] (or a row of them).
/// * [ScreenHeader.pushed] — a pushed screen: back [IconAction], `title`
///   with an optional `meta` line under it, optional trailing [TextAction].
class ScreenHeader extends StatelessWidget {
  /// Tab-root header ("Today", "Progress", "Hub").
  const ScreenHeader({super.key, required this.title, this.meta, this.trailing})
    : pushed = false,
      onBack = null;

  /// Pushed-screen header ("Pull Day A" / "Week 4 · 24:10" … "Finish").
  /// [onBack] defaults to `Navigator.maybePop`.
  const ScreenHeader.pushed({
    super.key,
    required this.title,
    this.meta,
    this.trailing,
    this.onBack,
  }) : pushed = true;

  final String title;

  /// Above the title on a tab root (the date on Today); below it on a
  /// pushed screen ("Week 4 · 24:10").
  final String? meta;

  /// Tab root: an [IconAction]. Pushed: a [TextAction] (`large: true`).
  final Widget? trailing;

  final bool pushed;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final top = MediaQuery.paddingOf(context).top;

    final Widget body;
    if (pushed) {
      body = Row(
        children: [
          IconAction(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Back',
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (meta != null)
                  Text(
                    meta!,
                    style: t.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpace.sm),
            trailing!,
          ],
        ],
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (meta != null) Text(meta!, style: t.meta),
                Text(
                  title,
                  style: t.display,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpace.sm),
            trailing!,
          ],
        ],
      );
    }

    return Semantics(
      header: true,
      child: ColoredBox(
        color: c.background,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.gutter,
            top + (pushed ? AppSpace.sm : AppSpace.md),
            AppSpace.gutter,
            AppSpace.md,
          ),
          child: body,
        ),
      ),
    );
  }
}

/// One destination of an [AppTabBar].
class AppTabItem {
  const AppTabItem(this.label, {this.icon});

  final String label;

  /// Optional icon before the label. The shell uses labels only.
  final IconData? icon;
}

/// The floating tab bar: a centred `surfaceHigh` pill with one soft shadow.
/// The selected item is `text` on a 12% white fill, the others `textMuted`.
/// Behind it a short fade into `background` keeps list content from showing
/// through. Use as `Scaffold.bottomNavigationBar` with `extendBody: true`.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.fade = true,
  });

  final List<AppTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Draw the background fade behind the bar (off for inline previews).
  final bool fade;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final bottom = MediaQuery.paddingOf(context).bottom;

    final pill = Container(
      padding: const EdgeInsets.all(AppSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.full),
        boxShadow: [
          BoxShadow(
            color: c.tabBarShadow,
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++)
            Semantics(
              button: true,
              selected: i == selectedIndex,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  height: 40,
                  constraints: const BoxConstraints(minWidth: 76),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: i == selectedIndex ? c.selectedFill : c.surfaceHigh,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (items[i].icon != null) ...[
                        Icon(
                          items[i].icon,
                          size: 18,
                          color: i == selectedIndex ? c.text : c.textMuted,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        items[i].label,
                        style: i == selectedIndex
                            ? t.meta.copyWith(
                                color: c.text,
                                fontWeight: FontWeight.w700,
                              )
                            : t.meta,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!fade) return pill;
    // A short fade above the pill, then solid background behind it, so list
    // content never shows through or beside the bar.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: AppSpace.xl,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.backgroundClear, c.background],
            ),
          ),
        ),
        ColoredBox(
          color: c.background,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: (bottom > 0 ? bottom : AppSpace.md) + AppSpace.xs,
            ),
            child: Center(heightFactor: 1, child: pill),
          ),
        ),
      ],
    );
  }
}

/// The body of a bottom sheet: grab handle, `headline` [title] with an
/// optional trailing [TextAction], scrollable [child] with 16 padding, and
/// an optional [primary] button pinned at the bottom (usually a
/// [PrimaryButton]). Open it with [showAppSheet].
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.primary,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;

  /// Pinned under the content, above the keyboard and the gesture bar.
  final Widget? primary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mq = MediaQuery.of(context);
    final bottom = mq.viewInsets.bottom + mq.padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.sm),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.textFaint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.card,
                AppSpace.md,
                AppSpace.card,
                0,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Expanded(child: Text(title!, style: context.type.headline)),
                    ?trailing,
                  ],
                ),
              ),
            )
          else
            const SizedBox(height: AppSpace.sm),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.card,
                AppSpace.sm,
                AppSpace.card,
                AppSpace.card,
              ),
              child: child,
            ),
          ),
          if (primary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.card,
                0,
                AppSpace.card,
                AppSpace.card,
              ),
              child: primary,
            ),
        ],
      ),
    );
  }
}

/// Opens a modal bottom sheet styled for the kit (`sheet` fill, top radius
/// 24, scrim) and returns its result. [builder] usually returns an
/// [AppSheet]:
///
/// ```dart
/// final kg = await showAppSheet<double>(context, builder: (ctx) => AppSheet(
///   title: 'Log weigh-in',
///   primary: PrimaryButton(label: 'Save', onPressed: () => Navigator.pop(ctx, 80.0)),
///   child: ...,
/// ));
/// ```
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool useRootNavigator = false,
}) {
  final c = context.colors;
  return showModalBottomSheet<T>(
    context: context,
    builder: builder,
    isScrollControlled: true,
    isDismissible: isDismissible,
    useRootNavigator: useRootNavigator,
    useSafeArea: true,
    backgroundColor: c.sheetSurface,
    barrierColor: c.scrim,
    elevation: 0,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    ),
  );
}

/// What a list or card shows when it has nothing yet: an icon tile, one
/// `body` line, one `meta` line and at most one action (a [TextAction] or
/// a [SecondaryButton]). Centred.
///
/// Use [EmptyState.inline] inside a dashboard card that sits among other
/// cards (Today's "Bodyweight", "Challenges"): the same parts on one
/// left-aligned row, so an empty card stays as short as a full one.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  }) : inline = false;

  /// One row: icon tile, title over message, the action on the right.
  /// Pass a [TextAction] as [action].
  const EmptyState.inline({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  }) : inline = true;

  /// Whether this is the one-row variant.
  final bool inline;

  final IconData icon;

  /// One line: what is missing ("No sessions yet").
  final String title;

  /// One line: how to fill it ("Finish a workout to see it here").
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    if (inline) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpace.rowMin),
        child: Row(
          children: [
            IconTile(icon: icon),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: t.body),
                  if (message != null) Text(message!, style: t.meta),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: AppSpace.sm),
              action!,
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTile(icon: icon),
          const SizedBox(height: AppSpace.md),
          Text(title, style: t.body, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(message!, style: t.meta, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: AppSpace.md), action!],
        ],
      ),
    );
  }
}
