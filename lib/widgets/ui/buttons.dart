import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// The one white button of a screen ("Start workout", "Finish workout").
/// `cta` fill, height 48, radius 14, full width, optional leading icon.
/// Pass a null [onPressed] to show it disabled. Never two on one screen:
/// everything else is a [SecondaryButton] or a [TextAction].
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Fill the available width (default). False sizes it to its label.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _KitButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      expand: expand,
      background: c.cta,
      foreground: c.onCta,
    );
  }
}

/// Any button that is not the screen's primary action: "+ Add set",
/// "Edit program". `surfaceHigh` fill, `text` label, same shape as
/// [PrimaryButton]. Use [SecondaryButton.destructive] for delete and clear
/// actions (red label, same grey fill).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
  }) : destructive = false;

  const SecondaryButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
  }) : destructive = true;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _KitButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      expand: expand,
      background: c.surfaceHigh,
      foreground: destructive ? c.danger : c.text,
    );
  }
}

class _KitButton extends StatelessWidget {
  const _KitButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.expand,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      disabledBackgroundColor: c.surfaceHigh,
      disabledForegroundColor: c.textFaint,
      overlayColor: foreground,
      textStyle: context.type.button,
      elevation: 0,
      minimumSize: Size(expand ? double.infinity : 0, 48),
      fixedSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 20),
            label: text,
          );
  }
}

/// A text-only action in `accent`: "Switch", "Show all 5", "Skip", "Finish".
/// 13 / 600 with a 44 tap target and no container. Use [large] (15 / 700, the `button` style)
/// for the action in a pushed [ScreenHeader].
///
/// Inside a [CardHeader] it switches to a 32 high target on its own so the
/// header keeps its one-line height; pass [dense] for the same in other
/// tight spots (a card's last line).
class TextAction extends StatelessWidget {
  const TextAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.large = false,
    this.dense = false,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Optional leading icon (16), e.g. `Icons.add_rounded` for "Add goal".
  final IconData? icon;

  final bool large;

  /// 32 high tap target instead of 44.
  final bool dense;

  /// Override for the rare destructive text action: pass `colors.danger`.
  /// Defaults to `accent`.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = context.type.link;
    final style = large ? context.type.button : base;
    final fg = onPressed == null ? c.textFaint : (color ?? c.accent);
    final minHeight = dense || DenseActions.of(context) ? 32.0 : 44.0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.small),
        highlightColor: c.pressedOverlay,
        splashColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: AppSpace.xs),
                ],
                // Ellipsizes rather than overflowing in a narrow slot.
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round icon button: 40 circle in `surfaceHigh`, 20 icon in `text`.
/// Profile shortcut on Today, back button of a pushed [ScreenHeader],
/// header actions. Always give a [tooltip] for screen readers.
///
/// [IconAction.bare] drops the fill and draws the icon in `textMuted`: a
/// quiet 40 tap target for the secondary actions in a card header (an
/// exercise's notes and "more" menu), where a filled circle would compete
/// with the content.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  }) : bare = false;

  const IconAction.bare({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  }) : bare = true;

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  /// No fill, `textMuted` icon.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = onPressed == null ? c.textFaint : (bare ? c.textMuted : c.text);
    Widget button = Material(
      color: bare ? Colors.transparent : c.surfaceHigh,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        highlightColor: c.pressedOverlay,
        splashColor: c.pressedOverlay,
        child: SizedBox.square(
          dimension: 40,
          child: Icon(icon, size: 20, color: fg),
        ),
      ),
    );
    if (tooltip != null) button = Tooltip(message: tooltip!, child: button);
    return Semantics(button: true, label: tooltip, child: button);
  }
}

/// Makes [TextAction]s below it dense (32 high). [CardHeader] uses it for
/// its trailing action.
class DenseActions extends InheritedWidget {
  const DenseActions({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DenseActions>() != null;

  @override
  bool updateShouldNotify(DenseActions oldWidget) => false;
}

/// What a [RoundAction] shows.
enum RoundActionState {
  /// Not done today: `surfaceHigh` with a `textMuted` icon, so an idle
  /// check never reads as ticked.
  idle,

  /// Under way (a workout saved halfway): an `accent` wash and icon.
  active,

  /// Done today: solid `success` with a check. Tapping does it again.
  done,
}

/// The one action at the end of a row on Today (spec 3.5): a 40 circle
/// whose icon says what it does, a check to take a supplement, a play to
/// start a flash workout or attempt a challenge. Rows that track a day turn
/// it into a green check once done, so every list reads the same way.
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    this.state = RoundActionState.idle,
    this.onPressed,
  });

  final IconData icon;

  /// What it does, for screen readers and the long-press tooltip
  /// ("Take Creatine", "Start Quick Abs").
  final String label;
  final RoundActionState state;
  final VoidCallback? onPressed;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color fill, Color ink, IconData shown) = switch (state) {
      RoundActionState.idle => (c.surfaceHigh, c.textMuted, icon),
      RoundActionState.active => (c.wash(c.accent, 0.18), c.accent, icon),
      RoundActionState.done => (c.success, c.onSolid, Icons.check_rounded),
    };
    return Semantics(
      button: true,
      checked: state == RoundActionState.done ? true : null,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            onTap: onPressed,
            radius: size / 2 + 4,
            highlightColor: c.pressedOverlay,
            splashColor: c.pressedOverlay,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              width: size,
              height: size,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
              child: Icon(shown, size: 22, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}
