import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// Shows an exercise's coaching [note] as a small popover that grows out of
/// the widget behind [anchorKey] (or the top centre of the screen when there
/// is none). Swipe it up or sideways, or tap outside, to close. Swiping down
/// does nothing.
void showCoachingNote(
  BuildContext context,
  String note, {
  GlobalKey? anchorKey,
}) {
  final screen = MediaQuery.sizeOf(context);
  final topInset = MediaQuery.paddingOf(context).top;
  final rect = _rectOf(anchorKey);
  final anchor = rect?.center ?? Offset(screen.width / 2, topInset + 56);

  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close coaching note',
    barrierColor: context.colors.scrim,
    transitionDuration: const Duration(milliseconds: 220),
    // The popover animates itself (scale from the anchor), so no default fade.
    transitionBuilder: (ctx, anim, _, child) => child,
    pageBuilder: (ctx, anim, _) => _CoachingNotePopover(
      animation: anim,
      anchor: anchor,
      anchorBottom: rect?.bottom ?? anchor.dy + 16,
      note: note,
      onClose: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Screen-space rect of the widget behind [key], or null if not laid out.
Rect? _rectOf(GlobalKey? key) {
  final box = key?.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Small note-only popover that scales out of / back into its anchor.
class _CoachingNotePopover extends StatefulWidget {
  final Animation<double> animation;
  final Offset anchor; // centre of the anchor, in screen coordinates
  final double anchorBottom;
  final String note;
  final VoidCallback onClose;

  const _CoachingNotePopover({
    required this.animation,
    required this.anchor,
    required this.anchorBottom,
    required this.note,
    required this.onClose,
  });

  @override
  State<_CoachingNotePopover> createState() => _CoachingNotePopoverState();
}

class _CoachingNotePopoverState extends State<_CoachingNotePopover> {
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  Offset _drag = Offset.zero;

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  void _onPanEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    // Up or sideways dismisses; downward movement is ignored.
    final dismiss =
        _drag.dy < -40 ||
        _drag.dx.abs() > 60 ||
        v.dy < -400 ||
        v.dx.abs() > 600;
    if (dismiss) {
      widget.onClose();
    } else {
      setState(() => _drag = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width - 32 < 280.0 ? screen.width - 32 : 280.0;
    final left = (widget.anchor.dx - width / 2).clamp(
      16.0,
      screen.width - 16 - width,
    );
    final top = widget.anchorBottom + 8;
    final caretX = (widget.anchor.dx - left - 6).clamp(14.0, width - 26);

    final c = context.colors;
    final fill = c.surfaceHigh;

    final card = Container(
      constraints: BoxConstraints(maxHeight: screen.height * 0.4),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: SingleChildScrollView(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: AppSpace.sm),
              child: Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: c.textMuted,
              ),
            ),
            Expanded(child: Text(widget.note, style: context.type.body)),
          ],
        ),
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: AnimatedBuilder(
              animation: _curved,
              builder: (context, child) {
                final t = _curved.value.clamp(0.0, 1.0);
                return Opacity(
                  opacity: t,
                  // Scale about the icon's centre so it grows out of / shrinks
                  // back into the anchor.
                  child: Transform.scale(
                    scale: 0.02 + 0.98 * t,
                    origin: Offset(
                      widget.anchor.dx - left,
                      widget.anchor.dy - top,
                    ),
                    child: child,
                  ),
                );
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => setState(() {
                  _drag = Offset(
                    _drag.dx + d.delta.dx,
                    (_drag.dy + d.delta.dy).clamp(double.negativeInfinity, 0.0),
                  );
                }),
                onPanEnd: _onPanEnd,
                child: Transform.translate(
                  offset: _drag,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: -5,
                        left: caretX,
                        child: Transform.rotate(
                          angle: 0.785398,
                          child: Container(width: 12, height: 12, color: fill),
                        ),
                      ),
                      card,
                    ],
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
