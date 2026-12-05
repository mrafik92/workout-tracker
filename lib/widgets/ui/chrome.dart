import 'dart:ui' show ImageFilter;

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
  const AppTabItem(this.label, {this.icon, this.selectedIcon});

  /// The destination's name: shown as text, or read out by screen readers
  /// when the bar shows icons only.
  final String label;

  /// Optional icon (outlined), shown before the label, or alone when the
  /// bar's `showLabels` is false.
  final IconData? icon;

  /// The filled variant of [icon], shown while the item is selected.
  final IconData? selectedIcon;
}

/// The tab bar, after Philips Hue (spec addendum 2026-12-05): a full-width
/// strip of frosted glass ([AppColors.tabBarGlass] over an [AppBlur.chrome]
/// blur) that content scrolls under. Each item is an icon over a caps
/// label; the selected one is `text` with its filled icon, the others
/// `textMuted`. Use as `Scaffold.bottomNavigationBar` with
/// `extendBody: true`.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.glass = true,
    this.showLabels = true,
  });

  final List<AppTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Blur what scrolls under the bar and pad it for the gesture bar. Off
  /// for inline previews (the gallery), which draw the tint alone.
  final bool glass;

  /// Show each item's label. When false, items with an icon show the icon
  /// alone and keep the label for screen readers.
  final bool showLabels;

  /// Height of the bar above the gesture area.
  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = glass ? MediaQuery.paddingOf(context).bottom : 0.0;

    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: c.tabBarGlass,
        border: Border(top: BorderSide(color: c.tabBarEdge, width: 0.5)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _TabBarItem(
                    item: items[i],
                    selected: i == selectedIndex,
                    showLabel: showLabels || items[i].icon == null,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!glass) return bar;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: AppBlur.chrome,
          sigmaY: AppBlur.chrome,
        ),
        child: bar,
      ),
    );
  }
}

class _TabBarItem extends StatelessWidget {
  const _TabBarItem({
    required this.item,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final AppTabItem item;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final color = selected ? c.text : c.textMuted;
    final icon = item.icon;

    return Semantics(
      button: true,
      selected: selected,
      label: showLabel ? null : item.label,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightColor: c.pressedOverlay,
        splashColor: c.pressedOverlay,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null)
              Icon(
                selected ? item.selectedIcon ?? icon : icon,
                size: 24,
                color: color,
              ),
            if (icon != null && showLabel) const SizedBox(height: AppSpace.xs),
            if (showLabel)
              Text(
                item.label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.eyebrow.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The body of a bottom sheet: grab handle, `headline` [title] with an
/// optional trailing [TextAction] (or a short `meta` value) and an optional
/// `meta` [subtitle] under it, scrollable [child] with 16 padding, and an
/// optional [primary] button pinned at the bottom (usually a
/// [PrimaryButton]). Open it with [showAppSheet].
///
/// For a long list (an exercise library), pass [scrollableChild] and give a
/// child that scrolls itself (a `Column` with an `Expanded(ListView)`): the
/// sheet then opens to its full height and the list builds lazily.
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.primary,
    this.scrollableChild = false,
  });

  final String? title;

  /// One `meta` line under the title ("Barbell Row", "Set 2").
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  /// Pinned under the content, above the keyboard and the gesture bar.
  final Widget? primary;

  /// The child scrolls itself and fills the sheet's remaining height.
  final bool scrollableChild;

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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title!, style: context.type.headline),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: context.type.meta,
                              maxLines: 2,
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
                ),
              ),
            )
          else
            const SizedBox(height: AppSpace.sm),
          if (scrollableChild)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.card,
                  AppSpace.sm,
                  AppSpace.card,
                  0,
                ),
                child: child,
              ),
            )
          else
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
    backgroundColor: c.sheet,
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

/// Asks the user to confirm one action and returns true when they do,
/// false when they cancel, null when they dismiss the dialog. A flat `sheet`
/// dialog (radius 20) with a `headline` [title], a `body` [message] or a
/// custom [content], and two text buttons: [cancelLabel] in `textMuted` and
/// [confirmLabel] in `accent`, or in `danger` when [destructive] (delete,
/// discard, restart). Never a filled button: a dialog sits on a screen that
/// already has its one white button.
///
/// ```dart
/// final ok = await showAppConfirm(context,
///     title: 'Delete note?', message: 'This note will be removed.',
///     confirmLabel: 'Delete', destructive: true);
/// ```
Future<bool?> showAppConfirm(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  String cancelLabel = 'Cancel',
  required String confirmLabel,
  bool destructive = false,
}) {
  return showDialog<bool>(
    context: context,
    barrierColor: context.colors.scrim,
    builder: (ctx) => AppDialog(
      title: title,
      message: message,
      content: content,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      destructive: destructive,
      onCancel: () => Navigator.pop(ctx, false),
      onConfirm: () => Navigator.pop(ctx, true),
    ),
  );
}

/// The dialog [showAppConfirm] shows. Use it directly only when the
/// buttons need to do more than pop a bool.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.cancelLabel = 'Cancel',
    required this.confirmLabel,
    this.destructive = false,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;

  /// Plain body text. Ignored when [content] is given.
  final String? message;

  /// Custom body (a list of names under a sentence).
  final Widget? content;
  final String cancelLabel;
  final String confirmLabel;
  final bool destructive;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final body =
        content ??
        (message != null
            ? Text(message!, style: t.body.copyWith(color: c.textMuted))
            : null);
    return AlertDialog(
      backgroundColor: c.sheet,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      titlePadding: const EdgeInsets.fromLTRB(
        AppSpace.xl,
        AppSpace.xl,
        AppSpace.xl,
        0,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpace.xl,
        AppSpace.md,
        AppSpace.xl,
        0,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.md,
      ),
      title: Text(title, style: t.headline),
      content: body == null
          ? null
          : DefaultTextStyle.merge(
              style: t.body.copyWith(color: c.textMuted),
              child: body,
            ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.textMuted),
          onPressed: onCancel,
          child: Text(cancelLabel),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: destructive ? c.danger : c.accent,
          ),
          onPressed: onConfirm,
          child: Text(confirmLabel),
        ),
      ],
    );
  }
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
